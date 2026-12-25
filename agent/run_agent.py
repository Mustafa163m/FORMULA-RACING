#!/usr/bin/env python3
"""Bounded, manual GitHub coding agent for FORMULA-RACING.

The model can propose file contents only. It cannot run shell commands, access
GitHub credentials, modify workflows, or write outside the explicit source allowlist.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

API_URL = "https://api.runcrate.ai/v1/chat/completions"
ROOT = Path(__file__).resolve().parents[1]
MAX_CONTEXT_CHARS = 48_000
MAX_FILES = 6
MAX_FILE_CHARS = 100_000
ALLOWED_PREFIXES = (
    "Source/", "Tools/", "Config/", "iOS/Sources/",
    "GodotProject/scripts/", "GodotProject/scenes/",
)
ALLOWED_SUFFIXES = {".h", ".hpp", ".cpp", ".c", ".py", ".gd", ".tscn", ".ini", ".swift"}
PROTECTED_PREFIXES = (".github/", "agent/", ".agent/")
PROTECTED_NAMES = {".env", "credentials.json", "secrets.json"}

SYSTEM_PROMPT = """You are a careful senior game engineer working on FORMULA-RACING.
Return ONLY one valid JSON object with this exact shape:
{"summary":"short explanation","files":[{"path":"repo/relative/path","content":"complete UTF-8 file content"}]}
Do not return diffs, markdown fences, shell commands, or extra keys.
Only include files that genuinely need changes. Return at most 6 files.
Preserve existing architecture and avoid unrelated rewrites.
Do not add copyrighted F1 branding, real team logos, protected liveries, or extracted game assets.
Do not modify CI/workflow/agent/security files. The runner enforces path and size limits.
You cannot execute commands. Prefer small, testable changes and do not claim tests ran.
"""

def fail(message: str, code: int = 1) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(code)

def allowed(path_text: str) -> bool:
    if not isinstance(path_text, str) or not path_text or "\\" in path_text:
        return False
    p = Path(path_text)
    if p.is_absolute() or any(part in ("", ".", "..") for part in p.parts):
        return False
    normalized = p.as_posix()
    if normalized.startswith(PROTECTED_PREFIXES) or p.name.lower() in PROTECTED_NAMES:
        return False
    return normalized.startswith(ALLOWED_PREFIXES) and p.suffix.lower() in ALLOWED_SUFFIXES

def collect_context() -> str:
    chunks = []
    candidates = []
    for prefix in ALLOWED_PREFIXES:
        base = ROOT / prefix.rstrip("/")
        if base.exists():
            candidates.extend(sorted(base.rglob("*")))
    count = 0
    for path in candidates:
        if not path.is_file() or path.suffix.lower() not in ALLOWED_SUFFIXES:
            continue
        rel = path.relative_to(ROOT).as_posix()
        if not allowed(rel):
            continue
        try:
            content = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if len(content) > 12_000:
            content = content[:12_000] + "\n[TRUNCATED FOR CONTEXT]"
        block = f"\\n===== FILE: {rel} =====\\n{content}\\n"
        if count + len(block) > MAX_CONTEXT_CHARS:
            break
        chunks.append(block)
        count += len(block)
    return "".join(chunks)

def request_model(api_key: str, model: str, task: str, context: str) -> str:
    body = {
        "model": model,
        "temperature": 0.2,
        "max_tokens": 7000,
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": (
                "TASK:\\n" + task + "\\n\\nREPOSITORY CONTEXT:\\n" + context +
                "\\nReturn the requested JSON object only."
            )},
        ],
    }
    request = urllib.request.Request(
        API_URL,
        data=json.dumps(body).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": "Bearer " + api_key,
            "User-Agent": "formula-racing-bounded-agent",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=90) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        # Never print response bodies: they may contain provider diagnostics.
        if exc.code == 402:
            fail("Provider rejected the request with HTTP 402 (quota/free tier unavailable). No changes applied.")
        if exc.code in (401, 403):
            fail(f"Provider authentication/permission failed (HTTP {exc.code}). No changes applied.")
        fail(f"Provider request failed (HTTP {exc.code}). No changes applied.")
    except (urllib.error.URLError, TimeoutError):
        fail("Provider connection failed or timed out. No changes applied.")
    except (ValueError, UnicodeDecodeError):
        fail("Provider returned an unreadable response. No changes applied.")
    try:
        return payload["choices"][0]["message"]["content"]
    except (KeyError, IndexError, TypeError):
        fail("Provider response did not contain a chat completion. No changes applied.")

def parse_result(raw: str) -> dict:
    text = raw.strip()
    if text.startswith("```"):
        text = re.sub(r"^\`\`\`(?:json)?\\s*|\\s*\`\`\`$", "", text, flags=re.I)
    try:
        result = json.loads(text)
    except json.JSONDecodeError:
        fail("Model did not return valid JSON. No changes applied.")
    if not isinstance(result, dict) or set(result) != {"summary", "files"}:
        fail("Model JSON has an unexpected schema. No changes applied.")
    if not isinstance(result["summary"], str) or not isinstance(result["files"], list):
        fail("Model JSON fields have invalid types. No changes applied.")
    if not result["files"] or len(result["files"]) > MAX_FILES:
        fail(f"Model must return between 1 and {MAX_FILES} files. No changes applied.")
    seen = set()
    for item in result["files"]:
        if not isinstance(item, dict) or set(item) != {"path", "content"}:
            fail("A proposed file has an invalid schema. No changes applied.")
        path, content = item["path"], item["content"]
        if not allowed(path):
            fail(f"Blocked unsafe or unsupported path: {path!r}. No changes applied.")
        if path in seen:
            fail("Model proposed the same path more than once. No changes applied.")
        if not isinstance(content, str) or len(content) > MAX_FILE_CHARS:
            fail(f"Invalid or oversized content for {path}. No changes applied.")
        seen.add(path)
    return result

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--task", required=True)
    parser.add_argument("--model", required=True)
    args = parser.parse_args()
    task = args.task.strip()
    if not task or len(task) > 4000:
        fail("Task must contain 1–4000 characters.")
    api_key = os.environ.get("RUNCRATE_API_KEY", "").strip()
    if not api_key:
        fail("RUNCRATE_API_KEY secret is missing.")
    context = collect_context()
    if not context:
        fail("No allowlisted project source files were found.")
    raw = request_model(api_key, args.model, task, context)
    result = parse_result(raw)
    for item in result["files"]:
        destination = (ROOT / item["path"]).resolve()
        if ROOT not in destination.parents:
            fail("Path escaped repository root. No changes applied.")
    for item in result["files"]:
        destination = ROOT / item["path"]
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(item["content"], encoding="utf-8", newline="\\n")
        print("Updated:", item["path"])
    print("Agent summary:", result["summary"])
    print("Proposed files written:", len(result["files"]))

if __name__ == "__main__":
    main()
