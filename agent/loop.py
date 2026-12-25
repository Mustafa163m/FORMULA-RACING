"""The agent loop: ask the model, run its tool calls, stop at a limit."""
import collections
import json
import time

from . import prompts, tools
from .providers import ProviderError
from .util import log, redact

STOP_AND_CONTINUE = {"paused_rounds", "paused_time", "paused_tokens"}


class Agent:
    schemas = tools.SCHEMAS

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

    def _request(self, messages, start):
        """One model call with a small number of retries for temporary errors."""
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
                return self.provider.complete(messages, self.schemas)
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
        system += getattr(self.task, "role", "")
        progress = prompts.progress_text(self.state, self.workspace.changed)
        return [{"role": "system", "content": system},
                {"role": "user", "content": prompts.task_message(self.task, progress)}]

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
            self.state["notes"] = (self.state["notes"] + [redact(args.get("note", ""))[:600]])[-30:]
            return "noted", None
        if name == "finish":
            return self._finish(args)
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
        return "ok", "done"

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
            except ProviderError as exc:
                status = "waiting_quota" if exc.kind == "rate" else "provider_error"
                reason = str(exc)
                break
            st["rounds"] += 1
            self.run_rounds += 1
            st["tokens"]["prompt"] += usage["prompt"]
            st["tokens"]["completion"] += usage["completion"]
            self.run_tokens += usage["prompt"] + usage["completion"]
            st["cost_usd"] = round(st.get("cost_usd", 0.0)
                                   + usage["prompt"] / 1e6 * self.settings.get("usd_per_mtok_input", 0)
                                   + usage["completion"] / 1e6 * self.settings.get("usd_per_mtok_output", 0), 6)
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
