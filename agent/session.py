"""prepare -> work -> publish. prepare and publish hold the GitHub token and never
call a model; work holds the model key and has no GitHub write access."""
import datetime
import json
import os
import re
import shutil

from . import blender, config as config_mod
from . import context, gitio, loop, pool as pool_mod, tasks as tasks_mod, team as team_mod
from .checks import Checker, PyChecker
from .providers import OpenAICompatible, Scripted
from .sandbox import Sandbox
from .util import AgentError, log, no_mentions, redact

STATE_BRANCH = "agent-state"
BRANCH_PREFIX = "ai-task/"
SELF_BASE = "ai-agent-development"   # where the agent's own code lives
CODE_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def now():
    return datetime.datetime.now(datetime.timezone.utc)


def write_json(path, value):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(value, fh, ensure_ascii=False, indent=1)


def read_json(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def new_state(task, old=None):
    old = old or {}
    return {"task_id": task.id, "task_hash": task.hash, "title": task.title, "status": "new",
            "reason": "", "runs": 0, "rounds": 0, "tokens": {"prompt": 0, "completion": 0},
            "cost_usd": 0.0, "plan": [], "notes": [], "last_actions": [], "last_check": "",
            "checks_ok": None, "checks_ran": [], "mock_position": 0, "summary": "",
            "files_changed": [], "pr_url": old.get("pr_url", ""), "updated_at": ""}


# ---- the queue --------------------------------------------------------------
def load_queue(repo, cfg, tasks_dir):
    """Task files, the ready team tasks, and everything saved about them."""
    tasks, problems = tasks_mod.load_all(tasks_dir)
    for problem in problems:
        log("skipped task file: " + problem)
    state_sha = gitio.fetch_branch(repo, STATE_BRANCH, auth=True)
    states, usage, rosters = {}, {}, {}
    if state_sha:
        usage = json.loads(gitio.show(repo, state_sha, "usage.json") or "{}")

    def stored(path):
        text = gitio.show(repo, state_sha, path) if state_sha else None
        return json.loads(text) if text else None

    # A manager's hires join the queue after the task files, one step at a time.
    # Pausing the manager's task file pauses its whole team.
    for task in list(tasks.values()):
        if task.header.get("kind") != "manager":
            continue
        roster = team_mod.clean_roster(stored(f"team/{task.id}.json") or {}, task.id)
        rosters[task.id] = roster
        for item in roster["tasks"]:
            value = stored(f"state/{item['id']}.json")
            if value:
                states[item["id"]] = value
        if task.header.get("status") not in ("paused", "cancelled"):
            base = task.header.get("base") or cfg["default_base"]
            for worker in team_mod.ready_tasks(roster, states, base):
                tasks.setdefault(worker.id, worker)
    for task_id in tasks:
        value = stored(f"state/{task_id}.json")
        if value:
            states[task_id] = value
    return tasks, states, usage, rosters, state_sha, stored


def tried_in_this_run(task, state):
    """Already stopped in this workflow run: later steps must not repeat it."""
    run_id = os.environ.get("GITHUB_RUN_ID", "")
    return bool(run_id and state and state.get("task_hash") == task.hash
                and state.get("run_id") == run_id and state.get("status") not in loop.STOP_AND_CONTINUE)


def self_test_only(cfg):
    return cfg["providers"].get(cfg["provider"], {}).get("self_test_only")


def trigger_request(tasks_dir, changed, requested):
    if "agent/tasks/trigger.txt" in changed and not requested:
        try:
            with open(os.path.join(tasks_dir, "trigger.txt"), encoding="utf-8") as fh:
                first = fh.readline().strip()
            return first if tasks_mod.ID_PATTERN.match(first) else "", True
        except OSError:
            pass
    return requested, False


def changed_tasks(changed):
    return [os.path.basename(p)[:-3] for p in changed
            if p.startswith("agent/tasks/") and p.endswith(".md")]


def plan(repo, cfg, requested="", changed=(), tasks_dir=None):
    """The tasks the next wave runs side by side."""
    tasks_dir = tasks_dir or os.path.join(CODE_ROOT, "agent", "tasks")
    if not cfg["enabled"]:
        return []
    requested, from_trigger = trigger_request(tasks_dir, changed, requested)
    tasks, states, _, _, _, _ = load_queue(repo, cfg, tasks_dir)
    if requested in tasks:
        tasks_to_try = [requested]
    elif requested and not from_trigger:
        raise AgentError(f"there is no task file agent/tasks/{requested}.md")
    else:
        tasks_to_try = [t for t in changed_tasks(changed) if t in tasks] + list(tasks)
    picked = []
    for task_id in dict.fromkeys(tasks_to_try):
        task, state = tasks[task_id], states.get(task_id)
        if self_test_only(cfg) and not task.header.get("provider"):
            continue
        if task_id != requested and task.header.get("status") in ("paused", "cancelled"):
            continue
        if team_mod.finished(task, state) or tried_in_this_run(task, state):
            continue
        picked.append({"task": task_id, "slot": len(picked),
                       "blender": "true" if task.header.get("tools") == "blender" or (
                           task.team and re.search(r"blender|\.glb|3d model", task.body, re.I)) else "false"})
        if len(picked) >= cfg["parallel"]:
            break
    return picked


# ---- prepare ----------------------------------------------------------------
def prepare(repo, session_dir, cfg, requested="", changed=(), tasks_dir=None):
    tasks_dir = tasks_dir or os.path.join(CODE_ROOT, "agent", "tasks")
    os.makedirs(session_dir, exist_ok=True)

    def done(reason):
        log(f"nothing to do: {reason}")
        write_json(os.path.join(session_dir, "session.json"), {"action": "skip", "reason": reason})
        return False

    if not cfg["enabled"]:
        return done('"enabled" is false in agent/config.json')
    requested, from_trigger = trigger_request(tasks_dir, changed, requested)
    tasks, states, usage, rosters, state_sha, stored = load_queue(repo, cfg, tasks_dir)
    if from_trigger and requested not in tasks:
        requested = ""
    if self_test_only(cfg):
        # The scripted test model must never consume real tasks.
        tasks = {k: t for k, t in tasks.items() if t.header.get("provider")}
        if not tasks or (requested and requested not in tasks):
            return done("no real model is approved yet (see agent/GUIDE.md)")

    task = tasks_mod.select(tasks, states, requested, changed_tasks(changed))
    if task is None:
        if self_test_only(cfg):
            return done("no real model is approved yet (see agent/GUIDE.md)")
        return done("every task is finished")

    old = states.get(task.id)
    if old and old.get("task_hash") == task.hash:
        if old.get("status") == "done":
            return done(f"task {task.id} is already done")
        if tried_in_this_run(task, old):
            return done(f"task {task.id} stopped with '{old['status']}' in this run")
        state = old
    else:
        state = new_state(task, old)

    own_code = task.header.get("kind") == "self"
    base = SELF_BASE if own_code else task.header.get("base") or cfg["default_base"]
    if not own_code and base not in cfg["allowed_bases"]:
        raise AgentError(f"base branch '{base}' is not in allowed_bases")
    scopes = ["agent/"] if own_code else cfg["write_scope"]
    if task.header.get("scope") and not own_code:
        scopes = [s.strip() for s in task.header["scope"].split(",") if s.strip()]
        if not all(any(s.startswith(a) for a in cfg["write_scope"]) and s.endswith("/")
                   and ".." not in s for s in scopes):
            raise AgentError("task scope must stay inside write_scope")

    base_sha = gitio.fetch_branch(repo, base, auth=True)
    if not base_sha:
        raise AgentError(f"base branch '{base}' does not exist")
    attempt = state.get("attempt", 0)
    branch = BRANCH_PREFIX + task.id + (f"-r{attempt}" if attempt else "")
    branch_sha = gitio.fetch_branch(repo, branch, auth=True)
    start_sha = base_sha  # what this task builds on, and what its checks compare with
    if task.team:
        start_sha = gitio.fetch_branch(repo, team_mod.TEAM_BRANCH_PREFIX + task.team, auth=True) or base_sha
    work = os.path.join(session_dir, "work")
    base_tree = os.path.join(session_dir, "base")
    gitio.git(repo, "worktree", "prune")
    gitio.git(repo, "worktree", "add", "--detach", "--force", work, branch_sha or start_sha)
    gitio.git(repo, "worktree", "add", "--detach", "--force", base_tree, start_sha)
    branch_files = []
    if branch_sha:
        diff = gitio.git(repo, "diff", "--name-only", f"{start_sha}...{branch_sha}")
        branch_files = [p for p in diff.stdout.decode().splitlines() if p]
    body = task.body
    if task.header.get("fix") and start_sha != base_sha:
        diff = gitio.git(repo, "diff", "--name-only", base_sha, start_sha).stdout.decode().splitlines()
        body += "\n\nFILES CHANGED BY THE TEAM SO FAR:\n" + "\n".join(diff[:80])

    history = []
    if task.header.get("kind") == "chat" and state_sha:
        listed = gitio.git(repo, "ls-tree", "--name-only", state_sha, "state/").stdout.decode().split()
        for path in sorted(p for p in listed if p.startswith("state/msg-") and p < f"state/{task.id}.json")[-4:]:
            old_state = stored(path) or {}
            history.append({"asked": old_state.get("title", ""), "answered": old_state.get("summary", "")})
    day = now().strftime("%Y-%m-%d")
    write_json(os.path.join(session_dir, "session.json"), {
        "action": "work", "task_id": task.id,
        "state": state, "work": work, "base_tree": base_tree, "base": base, "branch": branch,
        "parent_sha": branch_sha or start_sha, "scopes": scopes, "branch_files": branch_files,
        "usage_day": usage.get(day, {}), "team": task.team,
        "title": task.title, "body": body,
        "role": task.role + context.extra(stored("memory.json") or [], history),
        "header": task.header, "hash": task.hash,
        "roster": rosters.get(task.id) if task.header.get("kind") == "manager" else None})
    log(f"task {task.id} ({task.title[:60]}) on {branch} (base {base}); "
        + ("resuming saved progress" if state["runs"] else "first run"))
    return True


# ---- work -------------------------------------------------------------------
def build_provider(cfg, settings, position):
    if settings.get("type") == "scripted":
        with open(os.path.join(CODE_ROOT, settings["script"]), encoding="utf-8") as fh:
            return Scripted(json.load(fh), position)
    config_mod.check_provider_allowed(cfg, settings)
    key = os.environ.get(settings.get("key_env", ""), "")
    return OpenAICompatible(settings, key)


def build_pool(cfg, usage_day, slot):
    entries, skipped = pool_mod.usable_entries(cfg)
    if not entries:
        why = "; ".join(f"{name}: {reason}" for name, reason in skipped)
        missing_key = any("secret" in reason for _, reason in skipped)
        raise AgentError(("a key is missing; " if missing_key else "no model is approved; ")
                         + "no API request was sent. " + why[:900])
    log(f"model pool: {len(entries)} models ready")
    return pool_mod.Pool(entries, usage_day, slot)


def work(session_dir, out_dir, cfg, sandbox_factory=Sandbox, provider=None, slot=0):
    session = read_json(os.path.join(session_dir, "session.json"))
    os.makedirs(os.path.join(out_dir, "files"), exist_ok=True)
    if session["action"] != "work":
        write_json(os.path.join(out_dir, "manifest.json"), {"action": "skip"})
        return "skip"
    task = tasks_mod.Task(session["task_id"], session["header"], session["body"], session["hash"])
    task.team, task.role = session["team"], session["role"]
    task.title = session["title"]
    manager = task.header.get("kind") == "manager"
    state = session["state"]
    limits = dict(cfg["limits"])
    for header, key in (("max_rounds", "max_rounds_total"),
                        ("max_rounds_per_run", "max_rounds_per_run")):
        if task.header.get(header, "").isdigit():
            limits[key] = min(limits[key], int(task.header[header]))  # tasks may only lower

    workspace = tools_workspace(session, limits)
    name = task.header.get("provider") or cfg["provider"]
    settings, requests, rounds_before, agent = {}, 0, state["rounds"], None
    try:
        if name == "pool":
            provider = provider or build_pool(cfg, session["usage_day"], slot)
        else:
            settings = config_mod.provider_settings(cfg, name)
            if task.header.get("provider") and settings.get("type") != "scripted":
                raise AgentError("a task header may only choose a test (scripted) provider")
            provider = provider or build_provider(cfg, settings, state.get("mock_position", 0))
        if task.header.get("kind") == "self":
            checker = PyChecker(session["work"], sandbox_factory)
        else:
            checker = Checker(session["work"], session["base_tree"], sandbox_factory)
        kind = team_mod.Manager if manager else loop.Agent
        agent = kind(task, state, provider, settings, workspace, checker, limits,
                     usage_today=session["usage_day"].get(name, 0))
        agent.base_tree = session["base_tree"]
        agent.sandbox_factory = sandbox_factory
        agent.blender_bin = blender.available()
        agent.reviewing = not manager and (settings.get("type") != "scripted" or bool(settings.get("review")))
        state["new_notes"] = []
        if manager:
            agent.roster = session["roster"]
            wanted = task.header.get("min_agents", "")
            agent.min_agents = min(int(wanted), team_mod.MAX_AGENTS) if wanted.isdigit() else 1
        try:
            agent.run()
        finally:
            requests = agent.requests
    except AgentError as exc:
        blocked = "not approved" in str(exc) or "no model is approved" in str(exc)
        state["status"] = "waiting_approval" if blocked else "error"
        state["reason"] = redact(str(exc))
        log(f"stopped: {state['reason']}")
    except Exception as exc:  # keep the progress whatever happens
        state["status"] = "error"
        state["reason"] = redact(f"{type(exc).__name__}: {exc}")[:600]
        log(f"unexpected error: {state['reason']}")

    state["runs"] += 1
    state["run_id"] = os.environ.get("GITHUB_RUN_ID", "")
    state["updated_at"] = now().isoformat(timespec="seconds")
    state["files_changed"] = sorted(workspace.changed)
    files = []
    for rel in sorted(workspace.written_now):
        source = os.path.join(session["work"], rel)
        if os.path.isfile(source) and not os.path.islink(source):
            target = os.path.join(out_dir, "files", rel)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copyfile(source, target)
            files.append(rel)
    if isinstance(provider, pool_mod.Pool):
        usage, exhausted, model = provider.used, sorted(provider.exhausted), provider.model
    else:
        usage, exhausted, model = {name: requests}, [], settings.get("model", "")
    write_json(os.path.join(out_dir, "manifest.json"), {
        "action": "publish", "task_id": task.id, "team": task.team,
        "roster": session["roster"] if manager else None, "branch": session["branch"],
        "base": session["base"], "parent_sha": session["parent_sha"], "files": files,
        "provider": name, "model": model, "usage": usage, "exhausted": exhausted,
        "rounds_this_run": state["rounds"] - rounds_before})
    write_json(os.path.join(out_dir, "state.json"), state)
    with open(os.path.join(out_dir, "report.md"), "w", encoding="utf-8") as fh:
        fh.write(report(task, state, name, model))
    log(f"run finished: {state['status']} {state['reason']}")
    return state["status"]


def tools_workspace(session, limits):
    from .tools import Workspace
    return Workspace(session["work"], session["scopes"], limits, changed=session["branch_files"])


STATUS_AR = {
    "done": "اكتملت والفحوصات نجحت", "done_unverified": "اكتملت بدون فحص ناجح",
    "blocked": "متوقفة: النموذج ما گدر يكملها", "failed": "فشلت",
    "paused_rounds": "متوقفة مؤقتاً (حد الدورات) وتُستأنف", "paused_time": "متوقفة مؤقتاً (حد الوقت) وتُستأنف",
    "paused_tokens": "متوقفة مؤقتاً (حد التوكنات) وتُستأنف", "stopped_limit": "وصلت الحد الكلي للمهمة",
    "waiting_quota": "تنتظر تجدد حصة المزود", "waiting_approval": "تنتظر موافقتك على المزود",
    "provider_error": "خطأ من مزود النموذج", "error": "خطأ بالوكيل", "conflict": "تعارض بالفرع",
    "retry_conflict": "تعارض مع وكيل ثاني، تنعاد على النسخة الجديدة",
}


def report(task, state, provider, model):
    tokens = state["tokens"]
    checks = {True: "نجحت", False: "فشلت", None: "ما انعملت بعد آخر تعديل"}[state.get("checks_ok")]
    if not state["files_changed"]:
        checks = "ماكو تعديلات"
    lines = [f"## {task.title}", "",
             f"- المهمة: `{task.id}`",
             f"- الحالة: **{STATUS_AR.get(state['status'], state['status'])}** (`{state['status']}`)",
             f"- المزود والنموذج: `{provider}` / `{model}`",
             f"- التشغيلات: {state['runs']}، الدورات: {state['rounds']}",
             f"- التوكنات: دخل {tokens['prompt']}، خرج {tokens['completion']}؛ "
             f"الكلفة المقدرة: ${state.get('cost_usd', 0):.4f}",
             f"- الفحوصات: {checks}"]
    if state.get("reason"):
        lines += ["", "**السبب:**", "", "```", state["reason"], "```"]
    if state.get("models"):
        lines.append("- الموديلات اللي ردّت فعلاً: " + "، ".join(
            f"`{name}` ({count})" for name, count in state["models"].items()))
    if state.get("review"):
        lines.append("- المراجعة: " + state["review"][:600])
    if state.get("summary"):
        lines += ["", "### ملخص النموذج (غير مدقق)", "", state["summary"]]
    if state.get("files_changed"):
        lines += ["", "### الملفات المعدلة", ""] + [f"- `{f}`" for f in state["files_changed"]]
    if state.get("last_check"):
        lines += ["", "### آخر فحص", "", "```", state["last_check"][:3000], "```"]
    lines += ["", "**لم يُفحص:** الشكل والصوت ومعدل الإطارات على الآيفون. راجع التغييرات قبل الدمج، "
              "لأن دمجها بفرع اللعبة يشغل كودها داخل GitHub Actions."]
    return no_mentions(redact("\n".join(lines))) + "\n"
