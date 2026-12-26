"""A pool of free models from several providers. When one is used up or failing, the
next one takes over. Each provider's own limits are respected: nothing here creates
extra accounts or keys to get around them.

config.json:
  "providers": {"groq": {"base_url": ..., "key_env": "GROQ_API_KEY", ...}},
  "pool": [{"provider": "groq", "model": "openai/gpt-oss-120b", "tier": 2, "rpd": 100}]
  "approved": ["groq:*", "openrouter:openrouter/free"]      <- only these are called
"""
import json
import os
import time
import urllib.parse

from .providers import OpenAICompatible, ProviderError
from .util import log

EXHAUSTED = "_exhausted"   # key inside one day's usage record
DAILY_HINTS = ("per-day", "per day", "perday", "daily", "requests per day", "(rpd)", "(tpd)")


class Switched(Exception):
    """Another model takes over: the conversation must be rebuilt, because one
    provider's messages (tool call signatures) are not valid for another."""


def approvals(cfg):
    value = cfg.get("approved") or []
    return [value] if isinstance(value, str) else [v for v in value if isinstance(v, str)]


def is_approved(cfg, provider, model):
    wanted = approvals(cfg)
    return f"{provider}:{model}" in wanted or f"{provider}:*" in wanted


class Entry:
    def __init__(self, item, settings, order):
        self.provider, self.model = item["provider"], item["model"]
        self.tier = item.get("tier", 5)
        self.rpd = item.get("rpd", 0)
        # Providers with one quota for all models share a bucket.
        self.bucket = settings.get("shared_bucket") or f"{self.provider}:{self.model}"
        self.max_request_chars = item.get("max_request_chars", settings.get("max_request_chars", 0))
        self.settings = dict(settings, name=self.provider, model=self.model)
        for key in ("max_output_tokens", "extra_body", "requests_per_minute"):
            if key in item:
                self.settings[key] = item[key]
        self.order = order
        self.until = 0.0      # cooling down
        self.errors = 0

    @property
    def id(self):
        return f"{self.provider}:{self.model}"


def usable_entries(cfg, environ=None):
    """(entries that may be called now, [(id, why not)])."""
    environ = os.environ if environ is None else environ
    ready, skipped = [], []
    for order, item in enumerate(cfg.get("pool", [])):
        settings = cfg["providers"].get(item.get("provider"))
        name = f"{item.get('provider')}:{item.get('model')}"
        if settings is None or not item.get("model"):
            skipped.append((name, "not defined"))
            continue
        url = urllib.parse.urlparse(settings.get("base_url", ""))
        price_in, price_out = settings.get("usd_per_mtok_input"), settings.get("usd_per_mtok_output")
        if not is_approved(cfg, item["provider"], item["model"]):
            skipped.append((name, "not approved"))
        elif url.scheme != "https" and url.hostname not in ("127.0.0.1", "localhost"):
            skipped.append((name, "base_url must use https"))
        elif price_in is None or price_out is None or price_in > 0 or price_out > 0:
            skipped.append((name, "not free"))
        elif not environ.get(settings.get("key_env", "")):
            skipped.append((name, f"the secret {settings.get('key_env')} is not set"))
        else:
            ready.append(Entry(item, settings, order))
    return ready, skipped


class Pool:
    managed = True   # pacing and retries happen here, not in the agent loop

    def __init__(self, entries, usage_today=None, slot=0, client=None,
                 clock=time.monotonic, sleep=time.sleep, max_wait=90):
        usage_today = usage_today or {}
        self.entries = self._spread(sorted(entries, key=lambda e: (e.tier, e.order)), slot)
        self.used_before = {k: v for k, v in usage_today.items() if k != EXHAUSTED}
        self.exhausted = set(usage_today.get(EXHAUSTED, []))
        self.used = {}            # requests made now, per bucket
        self.dead = {}            # entry id -> reason
        self.clock, self.sleep, self.max_wait = clock, sleep, max_wait
        self.client = client or (lambda e: OpenAICompatible(
            e.settings, os.environ.get(e.settings.get("key_env", ""), "")))
        self.clients = {}
        self.last = None          # entry that answered last
        self.last_call = {}       # provider -> time of the last request
        self.position = 0
        self.model = self.entries[0].model if self.entries else ""

    @staticmethod
    def _spread(entries, slot):
        """Parallel agents start on different models of the same tier."""
        out = []
        for tier in sorted({e.tier for e in entries}):
            group = [e for e in entries if e.tier == tier]
            shift = slot % len(group)
            out += group[shift:] + group[:shift]
        return out

    def _left(self, e):
        if e.bucket in self.exhausted or e.id in self.dead:
            return False
        return not e.rpd or self.used_before.get(e.bucket, 0) + self.used.get(e.bucket, 0) < e.rpd

    def _pick(self, size):
        fitting = [e for e in self.entries
                   if self._left(e) and (not e.max_request_chars or size <= e.max_request_chars)]
        now = self.clock()
        for entry in fitting:
            if entry.until <= now:
                return entry
        if fitting:  # everything is cooling down: wait for the first, if that is soon
            entry = min(fitting, key=lambda e: e.until)
            if entry.until - now <= self.max_wait:
                self.sleep(entry.until - now)
                entry.until = 0.0
                return entry
        return None

    def complete(self, messages, tools):
        size = len(json.dumps(messages)) + len(json.dumps(tools))
        history = any(m.get("role") == "assistant" for m in messages)
        while True:
            entry = self._pick(size)
            if entry is None:
                why = "; ".join(f"{k}: {v}" for k, v in list(self.dead.items())[:6])
                raise ProviderError("rate", "every approved free model is used up or unavailable "
                                    f"for now. {why}")
            if history and self.last is not None and entry is not self.last:
                self.last = entry
                raise Switched(entry.id)
            self.last = entry
            self.model = entry.model
            rpm = entry.settings.get("requests_per_minute")
            if rpm and entry.provider in self.last_call:
                wait = 60.0 / rpm - (self.clock() - self.last_call[entry.provider])
                if wait > 0:
                    self.sleep(wait)
            self.last_call[entry.provider] = self.clock()
            self.used[entry.bucket] = self.used.get(entry.bucket, 0) + 1
            client = self.clients.get(entry.id) or self.clients.setdefault(entry.id, self.client(entry))
            try:
                message, usage = client.complete(messages, tools)
                entry.errors = 0
                usage.setdefault("model", entry.model)
                return message, usage
            except ProviderError as exc:
                self._failed(entry, exc, size)

    def _failed(self, entry, exc, size):
        text = str(exc).lower()
        entry.errors += 1
        log(f"{entry.id}: {exc.kind} error" + (f" (HTTP {exc.status})" if exc.status else ""))
        if exc.kind in ("auth", "payment"):
            for other in self.entries:  # the key or account is the problem
                if other.provider == entry.provider:
                    self.dead[other.id] = f"{exc.kind}: HTTP {exc.status}"
        elif exc.status == 413 or (exc.status == 400 and ("context" in text or "too large" in text)):
            entry.max_request_chars = max(size - 1, 1)
        elif exc.kind == "rate":
            if exc.retry_after > 900 or any(h in text for h in DAILY_HINTS):
                self.exhausted.add(entry.bucket)
            else:
                entry.until = self.clock() + (exc.retry_after or min(20.0 * entry.errors, 120.0))
                if entry.errors >= 4:
                    self.dead[entry.id] = "kept refusing for rate limits"
        elif exc.kind == "bad_request":
            self.dead[entry.id] = f"refused the request: HTTP {exc.status}"
        else:  # server or network
            entry.until = self.clock() + 10.0 * entry.errors
            if entry.errors >= 3:
                self.dead[entry.id] = f"{exc.kind} errors"
