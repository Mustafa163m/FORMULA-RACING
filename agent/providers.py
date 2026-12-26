"""Model providers. Anything that speaks the OpenAI chat-completions format with tool
calls (Gemini, Groq, OpenRouter, Mistral, Cerebras, a self-hosted server...) is added
in config.json without code changes. 'scripted' replays a file and calls nothing."""
import json
import urllib.error
import urllib.request

from .util import redact, register_secret


class ProviderError(Exception):
    def __init__(self, kind, message, status=0, retry_after=0.0):
        super().__init__(redact(message)[:800])
        self.kind = kind  # auth, payment, rate, server, network, bad_request
        self.status = status
        self.retry_after = retry_after


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect would forward the Authorization header to another host."""

    def redirect_request(self, *args, **kwargs):
        return None


class OpenAICompatible:
    def __init__(self, settings, api_key="", timeout=180):
        self.settings = settings
        self.url = settings["base_url"].rstrip("/") + "/chat/completions"
        self.model = settings["model"]
        self.api_key = api_key
        self.timeout = timeout
        self.position = 0
        register_secret(api_key)

    def complete(self, messages, tools):
        s = self.settings
        body = {"model": self.model, "messages": messages, "tools": tools,
                "tool_choice": "auto",
                s.get("max_tokens_param", "max_tokens"): s.get("max_output_tokens", 4096)}
        body.update(s.get("extra_body", {}))
        data = json.dumps(body).encode()
        headers = {"Content-Type": "application/json", "User-Agent": "formula-racing-agent/1"}
        if self.api_key:
            headers["Authorization"] = "Bearer " + self.api_key
        request = urllib.request.Request(self.url, data=data, headers=headers, method="POST")
        try:
            with urllib.request.build_opener(_NoRedirect).open(request, timeout=self.timeout) as r:
                payload = json.loads(r.read().decode("utf-8", "replace"))
        except urllib.error.HTTPError as exc:
            raise _http_error(exc)
        except (urllib.error.URLError, OSError) as exc:
            raise ProviderError("network", f"network error: {getattr(exc, 'reason', exc)}")
        except ValueError:
            raise ProviderError("server", "the provider did not return JSON")
        try:
            message = payload["choices"][0]["message"]
        except (KeyError, IndexError, TypeError):
            raise ProviderError("server", "unexpected response: " + json.dumps(payload)[:500])
        usage = payload.get("usage") or {}
        prompt = usage.get("prompt_tokens") or len(data) // 3
        completion = usage.get("completion_tokens") or len(json.dumps(message)) // 3
        return message, {"prompt": int(prompt), "completion": int(completion),
                         "model": str(payload.get("model") or self.model)[:100]}


def _http_error(exc):
    status = exc.code
    try:
        text = exc.read(4000).decode("utf-8", "replace")
    except OSError:
        text = ""
    try:
        retry_after = float(exc.headers.get("Retry-After") or 0)
    except ValueError:
        retry_after = 0.0
    kind = {401: "auth", 403: "auth", 402: "payment", 429: "rate"}.get(status)
    if kind is None:
        kind = "server" if status >= 500 else "bad_request"
    # The full reason (error type, code, reset time) is kept for the report.
    return ProviderError(kind, f"HTTP {status}: {text}", status, retry_after)


class Scripted:
    """Replays assistant turns from a JSON file: used by the tests and the self-test."""

    def __init__(self, turns, position=0):
        self.turns = turns
        self.position = position
        self.model = "scripted"

    def complete(self, messages, tools):
        if self.position >= len(self.turns):
            return {"role": "assistant", "content": "script finished"}, {"prompt": 0, "completion": 0}
        turn = self.turns[self.position]
        calls = [{"id": f"call_{self.position}_{i}", "type": "function",
                  "function": {"name": c["name"], "arguments": json.dumps(c.get("arguments", {}))}}
                 for i, c in enumerate(turn.get("tool_calls", []))]
        self.position += 1
        message = {"role": "assistant", "content": turn.get("content")}
        if calls:
            message["tool_calls"] = calls
        return message, {"prompt": 100, "completion": 20}
