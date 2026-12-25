"""Logging and secret handling. Every string that reaches a log, a state file or a
pull request goes through redact()."""
import os
import re
import sys

SECRET_ENV_MARKERS = ("KEY", "TOKEN", "SECRET", "PASSWORD")

SECRET_PATTERNS = [
    re.compile(r"gh[pousr]_[A-Za-z0-9]{20,}"),
    re.compile(r"github_pat_[A-Za-z0-9_]{20,}"),
    re.compile(r"sk-[A-Za-z0-9_\-]{20,}"),
    re.compile(r"gsk_[A-Za-z0-9]{20,}"),
    re.compile(r"AIza[0-9A-Za-z_\-]{30,}"),
    re.compile(r"AKIA[0-9A-Z]{16}"),
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    re.compile(r"(?i)bearer\s+[A-Za-z0-9._\-]{24,}"),
]

_extra_secrets = set()


def register_secret(value):
    if value and len(value) >= 6:
        _extra_secrets.add(value)


def redact(text):
    text = str(text)
    values = set(_extra_secrets)
    for name, value in os.environ.items():
        if value and len(value) >= 8 and any(m in name.upper() for m in SECRET_ENV_MARKERS):
            values.add(value)
    for value in sorted(values, key=len, reverse=True):
        text = text.replace(value, "[REDACTED]")
    for pattern in SECRET_PATTERNS:
        text = pattern.sub("[REDACTED]", text)
    return text


def no_mentions(text):
    """Model text must not notify GitHub users from a pull request or commit."""
    return text.replace("@", "@\u200b")


def find_secrets(text):
    """True when text looks like it contains a credential."""
    return redact(text) != text


def log(message):
    """Print one redacted line. Model output must never be able to issue a GitHub
    Actions workflow command, so '::' at the start of a line is broken up."""
    safe = redact(message)
    safe = "\n".join(": :" + l.lstrip()[2:] if l.lstrip().startswith("::") else l
                     for l in safe.splitlines())
    print(safe, flush=True)
    sys.stdout.flush()


class AgentError(Exception):
    """A problem that stops the run with a readable message."""
