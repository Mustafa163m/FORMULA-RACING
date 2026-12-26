"""Loading and validating agent/config.json."""
import copy
import json
import os
import urllib.parse

from .util import AgentError

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_PATH = os.path.join(HERE, "config.json")

LIMIT_DEFAULTS = {
    "max_rounds_per_run": 20,
    "max_rounds_total": 60,
    "max_wall_minutes_per_run": 40,
    "max_tokens_per_run": 400000,
    "max_tokens_total": 1500000,
    "max_checks_per_run": 4,
    "context_max_chars": 120000,
    "max_files_per_task": 30,
    "max_file_bytes": 200000,
    "max_cost_usd": 0.0,
}

def load(path=None):
    path = path or DEFAULT_PATH
    try:
        with open(path, encoding="utf-8") as fh:
            cfg = json.load(fh)
    except (OSError, ValueError) as exc:
        raise AgentError(f"config.json cannot be read: {exc}")
    return validate(cfg)


def validate(cfg):
    cfg = copy.deepcopy(cfg)
    for key in ("provider", "providers", "default_base", "write_scope"):
        if key not in cfg:
            raise AgentError(f"config.json is missing '{key}'")
    limits = dict(LIMIT_DEFAULTS)
    limits.update(cfg.get("limits", {}))
    for name, value in limits.items():
        if name not in LIMIT_DEFAULTS:
            raise AgentError(f"unknown limit '{name}'")
        if not isinstance(value, (int, float)) or isinstance(value, bool) or value < 0:
            raise AgentError(f"limit '{name}' must be a positive number")
    cfg["limits"] = limits
    cfg.setdefault("enabled", True)
    cfg.setdefault("approved", "")
    cfg.setdefault("pool", [])
    cfg.setdefault("parallel", 1)
    if not isinstance(cfg["parallel"], int) or not 1 <= cfg["parallel"] <= 8:
        raise AgentError("parallel must be between 1 and 8")
    cfg.setdefault("allowed_bases", [cfg["default_base"]])
    for scope in cfg["write_scope"]:
        if scope.startswith(("/", ".")) or not scope.endswith("/") or ".." in scope:
            raise AgentError(f"write_scope entry '{scope}' must be a relative folder ending in /")
    return cfg


def provider_settings(cfg, name=None):
    name = name or cfg["provider"]
    settings = cfg["providers"].get(name)
    if settings is None:
        raise AgentError(f"provider '{name}' is not defined in config.json")
    settings = dict(settings)
    settings["name"] = name
    return settings


def check_provider_allowed(cfg, settings, environ=None):
    """The approval gate. A real provider is only called when the owner wrote
    '<provider>:<model>' into "approved", its key exists and, with max_cost_usd 0,
    its configured price is zero."""
    environ = os.environ if environ is None else environ
    if settings.get("type") == "scripted":
        return
    name, model = settings["name"], settings.get("model", "")
    if not model:
        raise AgentError(f"provider '{name}' has no model set")
    wanted = f"{name}:{model}"
    value = cfg.get("approved") or []
    listed = [value] if isinstance(value, str) else value
    if wanted not in listed and f"{name}:*" not in listed:
        raise AgentError(
            f"provider not approved: no API request was sent. To approve it, set "
            f"\"approved\": \"{wanted}\" in agent/config.json")
    url = urllib.parse.urlparse(settings.get("base_url", ""))
    if url.scheme != "https" and url.hostname not in ("127.0.0.1", "localhost"):
        raise AgentError("provider base_url must use https")
    price_in = settings.get("usd_per_mtok_input")
    price_out = settings.get("usd_per_mtok_output")
    if price_in is None or price_out is None:
        raise AgentError(f"provider '{name}' must declare its token prices (0 for a free tier)")
    if cfg["limits"]["max_cost_usd"] == 0 and (price_in > 0 or price_out > 0):
        raise AgentError("this provider has a price above zero and max_cost_usd is 0")
    key_env = settings.get("key_env", "")
    if key_env and not environ.get(key_env):
        raise AgentError(f"the secret {key_env} is not set in GitHub Actions secrets")
