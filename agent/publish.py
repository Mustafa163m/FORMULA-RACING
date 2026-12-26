"""Turns the output of a work run into a commit on ai-task/<id>, a pull request and
saved state. Everything is validated again here."""
import json
import os
import random
import re
import time
import urllib.error
import urllib.request

from . import gitio, policy, team as team_mod
from .loop import STOP_AND_CONTINUE
from .pool import EXHAUSTED
from .session import BRANCH_PREFIX, SELF_BASE, STATE_BRANCH, now, read_json
from .tasks import ID_PATTERN
from .util import AgentError, find_secrets, log, no_mentions, redact

AUTHOR = "formula-agent"


def load_files(out_dir, manifest, cfg):
    names = manifest["files"]
    if len(names) > cfg["limits"]["max_files_per_task"]:
        raise AgentError("too many files")
    own_code = manifest["base"] == SELF_BASE
    files, binary = {}, 0
    for rel in names:
        if policy.normalize(rel) != rel:
            raise AgentError(f"unsafe path {rel!r}")
        generated = not own_code and policy.is_generated(rel)
        if own_code:
            policy.check_self_write(rel)
        elif generated:
            policy.check_generated(rel)
        else:
            policy.check_write(rel, cfg["write_scope"])
        _, full = policy.resolve(os.path.join(out_dir, "files"), rel)
        size = os.path.getsize(full)
        limit = 8_000_000 if generated else 3_000_000 if rel.startswith("game/data/osm/") \
            else cfg["limits"]["max_file_bytes"]
        if size > limit:
            raise AgentError(f"{rel} is too large")
        with open(full, "rb") as fh:
            data = fh.read()
        if generated:
            binary += size
            magic = b"glTF" if rel.lower().endswith(".glb") else b"\x89PNG"
            if not data.startswith(magic) or binary > 24_000_000:
                raise AgentError(f"{rel} is not a valid or small enough model or image")
        elif find_secrets(data.decode("utf-8", "replace")):
            raise AgentError(f"{rel} looks like it contains a secret")
        files[rel] = data
    return files


def move_team(repo, head, team, task_id):
    """Put finished work on the shared branch; agents that ran side by side are merged."""
    target = team_mod.TEAM_BRANCH_PREFIX + team
    for _ in range(6):
        current = gitio.fetch_branch(repo, target)
        commit = head
        if current and gitio.git(repo, "merge-base", "--is-ancestor", current, head,
                                 check=False).returncode != 0:
            commit = gitio.merge(repo, current, head, f"agent team: merge {task_id}", AUTHOR)
            if not commit:
                return False
        if gitio.git(repo, "push", "origin", f"{commit}:refs/heads/{target}",
                     check=False).returncode == 0:
            return True
    return False


def publish(repo, out_dir, cfg, github=None):
    """Returns True when another segment should continue the task."""
    manifest = read_json(os.path.join(out_dir, "manifest.json"))
    if manifest["action"] != "publish":
        return False
    task_id, branch, base = manifest["task_id"], manifest["branch"], manifest["base"]
    if not ID_PATTERN.match(task_id) or not re.fullmatch(
            re.escape(BRANCH_PREFIX + task_id) + r"(-r[0-9])?", branch):
        raise AgentError("unexpected branch name in the manifest")
    if base not in cfg["allowed_bases"] and base != SELF_BASE:
        raise AgentError("unexpected base branch in the manifest")
    state = read_json(os.path.join(out_dir, "state.json"))
    with open(os.path.join(out_dir, "report.md"), encoding="utf-8") as fh:
        report = redact(fh.read())

    files = load_files(out_dir, manifest, cfg)
    parent = manifest["parent_sha"]
    if files:
        message = f"agent({task_id}): {state['title'][:60]} (run {state['runs']})"
        commit = gitio.commit_files(repo, parent, files, no_mentions(redact(message)), AUTHOR)
        if commit:
            pushed = gitio.git(repo, "push", "origin", f"{commit}:refs/heads/{branch}", check=False)
            if pushed.returncode != 0:
                state["status"] = "conflict"
                state["reason"] = redact("push refused: " + pushed.stderr.decode(errors="replace")[-400:])
                log(state["reason"])
            else:
                log(f"pushed {branch}: {len(files)} files")

    head = gitio.fetch_branch(repo, branch)
    team = manifest.get("team") or ""
    extra = {}
    if team or manifest.get("roster"):
        project = team or task_id
        if not ID_PATTERN.match(project):
            raise AgentError("unexpected team name in the manifest")
        stored = manifest.get("roster") or read_roster(repo, project)
        roster = team_mod.clean_roster(stored, project)
        if manifest.get("roster"):
            extra[f"team/{project}.json"] = roster
    if team and head and state["status"] == "done" and not move_team(repo, head, team, task_id):
        # Another agent changed the same lines first: redo this task on the new version.
        if state.get("attempt", 0) < 2:
            state["attempt"] = state.get("attempt", 0) + 1
            state.update(status="retry_conflict", plan=[], last_actions=[], last_check="",
                         checks_ok=None, reviewed=False)
            state["reason"] = "clashed with another agent; it will be redone"
        else:
            state["status"] = "conflict"
            state["reason"] = "clashed three times; the work stays on " + branch
        log(state["reason"])
    if team or manifest.get("roster"):
        states = read_states(repo, roster)
        states[task_id] = state
        if team and team_mod.all_finished(roster, states, base):
            url = next((s.get("pr_url") for s in states.values() if s.get("pr_url")), "")
            extra[f"reports/{project}-final.md"] = team_mod.final_report(roster, states, url)
        table = team_mod.report_table(roster, states)
        extra[f"reports/{project}-team.md"] = table
        team_head = gitio.fetch_branch(repo, team_mod.TEAM_BRANCH_PREFIX + project)
        if team_head and github and team_head != gitio.fetch_branch(repo, base):
            state["pr_url"] = github.pull_request(
                team_mod.TEAM_BRANCH_PREFIX + project, base, f"agent team: {project}",
                table[:50000] + "\nعمل فريق الوكلاء. يبقى مسودة حتى تراجعه؛ لا يندمج تلقائياً.",
                True) or ""
    elif head and github and state["status"] != "conflict":
        draft = state["status"] != "done"
        title = ("[WIP] " if draft else "") + no_mentions(f"agent: {state['title'][:80]}")
        body = report + "\nأنشأه وكيل المستودع (`agent/`). لا يندمج تلقائياً."
        state["pr_url"] = github.pull_request(branch, base, title, body, draft) or state.get("pr_url", "")

    save_state(repo, task_id, state, report, manifest, extra)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(report + (f"\n{state['pr_url']}\n" if state.get("pr_url") else ""))
    return state["status"] in STOP_AND_CONTINUE and manifest["rounds_this_run"] > 0


def read_roster(repo, project):
    parent = gitio.fetch_branch(repo, STATE_BRANCH)
    text = gitio.show(repo, parent, f"team/{project}.json") if parent else None
    return json.loads(text) if text else {}


def read_states(repo, roster):
    parent = gitio.fetch_branch(repo, STATE_BRANCH)
    states = {}
    for item in roster["tasks"] if parent else []:
        text = gitio.show(repo, parent, f"state/{item['id']}.json")
        if text:
            states[item["id"]] = json.loads(text)
    return states


def save_state(repo, task_id, state, report, manifest, extra=()):
    day = now().strftime("%Y-%m-%d")
    for attempt in range(8):  # parallel agents save at the same time
        parent = gitio.fetch_branch(repo, STATE_BRANCH)
        usage = json.loads((gitio.show(repo, parent, "usage.json") if parent else None) or "{}")
        today = usage.setdefault(day, {})
        for bucket, count in manifest.get("usage", {}).items():
            today[bucket] = today.get(bucket, 0) + int(count)
        if manifest.get("exhausted"):
            today[EXHAUSTED] = sorted(set(today.get(EXHAUSTED, [])) | set(manifest["exhausted"]))
        for old in sorted(usage)[:-14]:
            del usage[old]
        text = lambda value: redact(json.dumps(value, ensure_ascii=False, indent=1)).encode()
        others = {path: value.encode() if isinstance(value, str) else text(value)
                  for path, value in dict(extra).items()}
        if state.get("new_notes"):
            memory = json.loads((gitio.show(repo, parent, "memory.json") if parent else None) or "[]")
            memory += [f"{task_id}: {note}" for note in state["new_notes"]]
            others["memory.json"] = text(memory[-60:])
        commit = gitio.commit_files(repo, parent, {
            **others,
            f"state/{task_id}.json": text(state),
            f"reports/{task_id}.md": report.encode(),
            "usage.json": text(usage),
        }, f"state: {task_id} {state['status']}", AUTHOR)
        if not commit:
            return
        result = gitio.git(repo, "push", "origin", f"{commit}:refs/heads/{STATE_BRANCH}", check=False)
        if result.returncode == 0:
            log(f"state saved on branch {STATE_BRANCH}")
            return
        time.sleep(random.uniform(0.5, 1.5) * (attempt + 1))
    raise AgentError("could not save the state branch")


class GitHub:
    def __init__(self, token, repository, api="https://api.github.com"):
        self.token, self.repository, self.api = token, repository, api.rstrip("/")

    def _call(self, method, path, body=None):
        request = urllib.request.Request(
            f"{self.api}/repos/{self.repository}{path}", method=method,
            data=json.dumps(body).encode() if body is not None else None,
            headers={"Authorization": "Bearer " + self.token, "Accept": "application/vnd.github+json",
                     "Content-Type": "application/json", "User-Agent": "formula-racing-agent"})
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read() or b"null")

    def pull_request(self, branch, base, title, body, draft):
        owner = self.repository.split("/")[0]
        compare = f"https://github.com/{self.repository}/compare/{base}...{branch}?expand=1"
        try:
            found = self._call("GET", f"/pulls?state=open&head={owner}:{branch}&base={base}")
            if found:
                number = found[0]["number"]
                self._call("PATCH", f"/pulls/{number}", {"title": title, "body": body[:60000]})
                log(f"pull request updated: {found[0]['html_url']}")
                return found[0]["html_url"]
            made = self._call("POST", "/pulls", {"title": title, "head": branch, "base": base,
                                                 "body": body[:60000], "draft": draft})
            log(f"pull request opened: {made['html_url']}")
            return made["html_url"]
        except urllib.error.HTTPError as exc:
            detail = exc.read(600).decode("utf-8", "replace")
            log(f"could not open the pull request (HTTP {exc.code}): {detail}")
            log(f"open it by hand: {compare}")
            return compare
        except (urllib.error.URLError, OSError) as exc:
            log(f"could not reach GitHub for the pull request: {exc}")
            return compare
