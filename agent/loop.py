"""The agent loop: ask the model, run its tool calls, stop at a limit."""
import collections
import json
import time

import os
import re

from . import blender, context, prompts, review, tools, web
from .pool import Switched
from .providers import ProviderError
from .util import log, redact

STOP_AND_CONTINUE = {"paused_rounds", "paused_time", "paused_tokens", "retry_conflict"}


class Agent:
    schemas = tools.SCHEMAS
    reviewing = False   # ask for a second look before accepting code
    base_tree = None

    def __init__(self, task, state, provider, settings, workspace, checker, limits,
                 usage_today=0, clock=time.monotonic, sleep=time.sleep):
        self.task, self.state, self.provider = task, state, provider
        self.settings, self.workspace, self.checker = settings, workspace, checker
        self.limits = limits
        self.clock, self.sleep = clock, sleep
        self.usage_today = usage_today
        self.requests = 0
        self.run_tokens = 0
        self.run_rounds = 0
        self.checks = 0
        self.check_cache = None  # valid until the next write
        self.seen = collections.Counter()
        self.last_request = None
        self.web_calls = 0
        self.sandbox_factory = None
        self.blender_bin = ""

    def tool_schemas(self):
        extra = list(tools.RESEARCH)
        if any(s.startswith("game/") for s in self.workspace.scopes):
            extra.append(tools.OSM_FETCH)
        if self.blender_bin:
            extra.append(tools.BLENDER_RUN)
        return self.schemas + extra

    # ---- limits -------------------------------------------------------------
    def _limit_hit(self, start, context_chars):
        lim, st = self.limits, self.state
        if st["rounds"] >= lim["max_rounds_total"]:
            return "stopped_limit", "total round limit reached"
        total = st["tokens"]["prompt"] + st["tokens"]["completion"]
        estimate = context_chars // 3
        if total + estimate > lim["max_tokens_total"]:
            return "stopped_limit", "total token limit reached"
        daily = self.settings.get("max_requests_per_day")
        if daily and self.usage_today + self.requests >= daily:
            return "waiting_quota", "daily request limit for this provider reached"
        if self.run_rounds >= lim["max_rounds_per_run"]:
            return "paused_rounds", "round limit for one run reached"
        if (self.clock() - start) / 60 >= lim["max_wall_minutes_per_run"]:
            return "paused_time", "time limit for one run reached"
        if self.run_tokens + estimate > lim["max_tokens_per_run"]:
            return "paused_tokens", "token limit for one run reached"
        return None

    def _request(self, messages, start, schemas=None):
        """One model call with a small number of retries for temporary errors."""
        schemas = schemas or self.tool_schemas()
        if getattr(self.provider, "managed", False):  # the pool paces and retries itself
            before = sum(self.provider.used.values())
            try:
                return self.provider.complete(messages, schemas)
            finally:
                self.requests += sum(self.provider.used.values()) - before
        rpm = self.settings.get("requests_per_minute")
        attempts = 0
        while True:
            if rpm and self.last_request is not None:
                wait = 60.0 / rpm - (self.clock() - self.last_request)
                if wait > 0:
                    self.sleep(wait)
            self.last_request = self.clock()
            self.requests += 1
            try:
                return self.provider.complete(messages, schemas)
            except ProviderError as exc:
                attempts += 1
                retry = exc.kind in ("server", "network", "rate") and attempts <= 3
                wait = exc.retry_after or 15.0 * attempts
                if exc.kind == "rate" and wait > 120:
                    retry = False
                if not retry:
                    raise
                log(f"provider {exc.kind} error, retrying in {wait:.0f}s")
                self.sleep(wait)

    # ---- context ------------------------------------------------------------
    def _fresh_messages(self):
        lim = self.limits
        system = prompts.SYSTEM.format(
            scopes=", ".join(self.workspace.scopes),
            limits=f"{lim['max_rounds_per_run']} rounds this run, "
                   f"{lim['max_checks_per_run']} check runs")
        if self.workspace.scopes == ["agent/"]:
            system += prompts.SELF
        system += getattr(self.task, "role", "")
        progress = prompts.progress_text(self.state, self.workspace.changed)
        return [{"role": "system", "content": system},
                {"role": "user", "content": prompts.task_message(
                    self.task, progress, context.repo_map(self.workspace.root))}]

    def _compact(self, messages):
        """Shrink old tool output; if still too large start a fresh conversation
        from the saved progress (the same thing a resumed run does)."""
        size = lambda: len(json.dumps(messages))
        if size() <= self.limits["context_max_chars"]:
            return messages
        for message in messages[2:-6]:
            if message.get("role") == "tool" and len(message["content"]) > 400:
                message["content"] = "[old result removed to save space; call the tool again]"
        if size() <= self.limits["context_max_chars"]:
            return messages
        log("context too large: restarting the conversation from saved progress")
        return self._fresh_messages()

    def _carry_over(self, old):
        """A new model takes over: rebuild from saved progress and repeat the latest
        results as plain text."""
        recent = [m["content"][:2500] for m in old if m.get("role") == "tool"][-4:]
        messages = self._fresh_messages()
        if recent:
            messages[1]["content"] += "\n\nLATEST TOOL RESULTS (yours, do not repeat these calls " \
                                      "without a reason):\n" + "\n---\n".join(recent)
        return messages

    def _osm(self, args):
        name = re.sub(r"[^a-z0-9_-]+", "-", str(args.get("name", "")).lower()).strip("-")[:40]
        if not name:
            return "error: give a short English name"
        try:
            data = web.osm_fetch(args.get("south"), args.get("west"), args.get("north"), args.get("east"))
            text = json.dumps(data, ensure_ascii=False, separators=(",", ":"))
            rel, full = tools.policy.resolve(self.workspace.root, f"game/data/osm/{name}.json")
            tools.policy.check_write(rel, self.workspace.scopes)
            if len(text.encode()) > 3_000_000:
                return "error: too much data; use a smaller box"
            limit = self.workspace.limits["max_file_bytes"]
            self.workspace.limits["max_file_bytes"] = 3_000_000
            try:
                self.workspace._store(rel, full, text)
            finally:
                self.workspace.limits["max_file_bytes"] = limit
        except (web.WebError, tools.policy.PathError, OSError, TypeError, ValueError) as exc:
            return f"error: {exc}"
        roads = sum("highway" in w["tags"] for w in data["ways"])
        buildings = sum("building" in w["tags"] for w in data["ways"])
        names = sorted({w["tags"]["name"] for w in data["ways"] if "name" in w["tags"]})[:20]
        return (f"saved {rel}: {roads} road pieces, {buildings} buildings, {len(data['points'])} points. "
                f"Named: {', '.join(names)}")

    def _blender(self, args):
        script = str(args.get("script", ""))
        try:
            rel, full = tools.policy.resolve(self.workspace.root, script)
        except tools.policy.PathError as exc:
            return f"error: {exc}"
        if not (rel.startswith("game/blender/") and rel.endswith(".py") and os.path.isfile(full)):
            return "error: write the script under game/blender/ first"
        try:
            output, files = blender.run(self.sandbox_factory(), self.workspace.root, rel, self.blender_bin)
        except Exception as exc:  # a sandbox problem must not end the task
            return f"error: Blender could not run: {exc}"
        saved, stem = [], os.path.splitext(os.path.basename(rel))[0]
        for name, data in files.items():
            folder = "docs/renders" if name.lower().endswith(".png") else "game/models"
            try:
                saved.append(self.workspace.store_generated(f"{folder}/{stem}/{name}", data))
            except tools.policy.PathError as exc:
                output += f"\n{name}: {exc}"
        if saved:
            self.check_cache = None
            self.state["checks_ok"] = None
        return redact(output) + ("\nsaved: " + ", ".join(saved) if saved else "\nno files were produced")

    # ---- tools --------------------------------------------------------------
    def _checks(self):
        if self.check_cache is not None:
            return self.check_cache
        if self.checks >= self.limits["max_checks_per_run"]:
            return None
        self.checks += 1
        log(f"running checks ({self.checks}/{self.limits['max_checks_per_run']})")
        result = self.checker.check(sorted(self.workspace.changed))
        log("checks passed" if result["ok"] else f"checks failed: {len(result['problems'])} problems")
        result["summary"] = redact(result["summary"])
        self.state["last_check"] = result["summary"]
        self.state["checks_ok"] = result["ok"]
        self.state["checks_ran"] = result["ran"]
        self.check_cache = result
        return result

    def _tool(self, name, args):
        """Return (text for the model, final status or None)."""
        if name == "run_checks":
            result = self._checks()
            return (result["summary"] if result else "error: no check runs left for this run"), None
        if name == "update_plan":
            steps = args.get("steps")
            if not isinstance(steps, list):
                return "error: steps must be a list", None
            self.state["plan"] = [{"text": redact(s.get("text", ""))[:300], "done": bool(s.get("done"))}
                                  for s in steps[:30] if isinstance(s, dict)]
            return "plan saved", None
        if name == "add_note":
            note = redact(args.get("note", ""))[:600]
            self.state["notes"] = (self.state["notes"] + [note])[-30:]
            self.state.setdefault("new_notes", []).append(note)
            return "noted", None
        if name == "finish":
            return self._finish(args)
        if name in tools.RESEARCH_NAMES or name == "osm_fetch":
            if name not in ("list_skills", "read_skill"):
                self.web_calls += 1
                if self.web_calls > tools.MAX_WEB_CALLS:
                    return "error: no web requests left for this run; use what you have", None
            if name == "osm_fetch":
                return self._osm(args), None
            return tools.call_research(name, args), None
        if name == "blender_run":
            if not self.blender_bin:
                return "error: Blender is not installed in this run", None
            return self._blender(args), None
        text = tools.call_workspace(self.workspace, name, args)
        if name in ("write_file", "replace_in_file") and not text.startswith("error"):
            self.check_cache = None
            self.state["checks_ok"] = None
        return text, None

    def _finish(self, args):
        status = args.get("status")
        if status not in ("done", "blocked"):
            return "error: status must be 'done' or 'blocked'", None
        self.state["summary"] = redact(args.get("summary", ""))[:4000]
        if status == "blocked":
            return "ok", "blocked"
        if self.workspace.changed and self.state.get("checks_ok") is not True:
            result = self._checks()
            if result is None:
                self.state["reason"] = "finished without passing checks (no check runs left)"
                return "ok", "done_unverified"
            if not result["ok"]:
                return "finish rejected: fix these first\n" + result["summary"], None
        if self.reviewing and self.workspace.changed and not self.state.get("reviewed"):
            problems = self._review()
            if problems:
                return "finish rejected by the reviewer; fix or explain, then finish again:\n" + problems, None
        return "ok", "done"

    def _count(self, usage):
        st = self.state
        st["tokens"]["prompt"] += usage["prompt"]
        st["tokens"]["completion"] += usage["completion"]
        self.run_tokens += usage["prompt"] + usage["completion"]
        st["cost_usd"] = round(st.get("cost_usd", 0.0)
                               + usage["prompt"] / 1e6 * self.settings.get("usd_per_mtok_input", 0)
                               + usage["completion"] / 1e6 * self.settings.get("usd_per_mtok_output", 0), 6)
        if usage.get("model"):
            models = st.setdefault("models", {})
            models[usage["model"]] = models.get(usage["model"], 0) + 1

    def _review(self):
        """One review per task. Returns the problems to fix, or ''."""
        change = review.diff(self.base_tree, self.workspace.root, sorted(self.workspace.changed))
        try:
            message, usage = self._request(review.messages(self.task, change), 0, [review.SCHEMA])
            self._count(usage)
            call = (message.get("tool_calls") or [])[0]["function"]
            verdict = tools.parse_arguments(call.get("arguments"))
        except (ProviderError, Switched, ValueError, IndexError, KeyError, TypeError):
            self.state["review"] = "not reviewed (the reviewer gave no usable answer)"
            return ""
        self.state["reviewed"] = True
        problems = redact(verdict.get("problems", ""))[:3000]
        if verdict.get("verdict") == "changes" and problems:
            self.state["review"] = "asked for changes: " + problems
            log("reviewer asked for changes")
            return problems
        self.state["review"] = "approved"
        log("reviewer approved")
        return ""

    # ---- main ---------------------------------------------------------------
    def run(self):
        start = self.clock()
        st = self.state
        messages = self._fresh_messages()
        silent = 0
        status, reason = None, ""
        while status is None:
            messages = self._compact(messages)
            hit = self._limit_hit(start, len(json.dumps(messages)))
            if hit:
                status, reason = hit
                break
            try:
                message, usage = self._request(messages, start)
            except Switched as exc:
                log(f"switching to {exc}")
                messages = self._carry_over(messages)
                continue
            except ProviderError as exc:
                status = "waiting_quota" if exc.kind == "rate" else "provider_error"
                reason = str(exc)
                break
            st["rounds"] += 1
            self.run_rounds += 1
            self._count(usage)
            # Sent back unchanged: some providers attach signatures they require.
            messages.append(message)
            calls = message.get("tool_calls") or []
            if not calls:
                silent += 1
                if silent >= 3:
                    status, reason = "failed", "the model stopped calling tools"
                    break
                messages.append({"role": "user", "content": prompts.NUDGE})
                continue
            silent = 0
            for call in calls:
                function = call.get("function") or {}
                name = function.get("name", "")
                try:
                    args = tools.parse_arguments(function.get("arguments"))
                except ValueError as exc:
                    args, output, final = {}, f"error: invalid arguments ({exc})", None
                else:
                    if status is not None:
                        output, final = "skipped: the task already ended", None
                    else:
                        output, final = self._tool(name, args)
                label = f"{name} {args.get('path', args.get('query', ''))}".strip()
                log(f"round {st['rounds']}: {label[:120]}" + (" -> error" if output.startswith("error") else ""))
                st["last_actions"] = (st["last_actions"] + [redact(label)[:160]])[-30:]
                messages.append({"role": "tool", "tool_call_id": call.get("id", ""), "content": output})
                if final:
                    status = final
                key = (name, json.dumps(args, sort_keys=True), output[:200])
                self.seen[key] += 1
                if status is None and self.seen[key] >= 4:
                    status, reason = "failed", f"the model repeated the same call: {label[:80]}"
        st["status"] = status
        if reason:
            st["reason"] = redact(reason)[:1000]
        elif status == "done":
            st["reason"] = ""
        st["mock_position"] = getattr(self.provider, "position", 0)
        return status
