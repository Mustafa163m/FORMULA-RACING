"""The only things the model can do. There is no shell, no network and no delete."""
import json
import os

from . import library, policy, web
from .util import find_secrets, redact

MAX_READ_LINES = 400
MAX_READ_CHARS = 24000
MAX_MATCHES = 60
SKIP_DIRS = {".git", ".godot", "__pycache__"}


def _fn(name, description, properties, required):
    return {"type": "function", "function": {
        "name": name, "description": description,
        "parameters": {"type": "object", "properties": properties, "required": required}}}


_STR = {"type": "string"}
_INT = {"type": "integer"}

SCHEMAS = [
    _fn("list_files", "List files under a folder.", {"path": _STR}, []),
    _fn("read_file", "Read a text file with line numbers (max 400 lines per call).",
        {"path": _STR, "start_line": _INT, "end_line": _INT}, ["path"]),
    _fn("search", "Find a text (not a regex) in files under a folder.",
        {"query": _STR, "path": _STR}, ["query"]),
    _fn("replace_in_file", "Replace one exact, unique piece of text in a file.",
        {"path": _STR, "old_text": _STR, "new_text": _STR}, ["path", "old_text", "new_text"]),
    _fn("write_file", "Create a file or overwrite it completely.",
        {"path": _STR, "content": _STR}, ["path", "content"]),
    _fn("run_checks", "Compile every script, run game/tests and the race simulation.", {}, []),
    _fn("update_plan", "Record the steps of the task and which are done.",
        {"steps": {"type": "array", "items": {"type": "object", "properties": {
            "text": _STR, "done": {"type": "boolean"}}, "required": ["text"]}}}, ["steps"]),
    _fn("add_note", "Save a fact you will need if the work resumes later.", {"note": _STR}, ["note"]),
    _fn("finish", "End the task. status is 'done' or 'blocked'.",
        {"status": {"type": "string", "enum": ["done", "blocked"]}, "summary": _STR},
        ["status", "summary"]),
]


RESEARCH = [
    _fn("list_skills", "Search the library of expert skills (Godot, Blender, game design, "
        "debugging, research, UI...).", {"query": _STR}, []),
    _fn("read_skill", "Read a skill found with list_skills. 'file' opens one of its reference files.",
        {"name": _STR, "file": _STR}, ["name"]),
    _fn("fetch_url", "Read a public https page as text.", {"url": _STR}, ["url"]),
    _fn("wiki_search", "Search Wikipedia (lang: en, ar...).", {"query": _STR, "lang": _STR}, ["query"]),
    _fn("osm_search", "Find a street or district on OpenStreetMap and get its bounding box.",
        {"query": _STR}, ["query"]),
]
_NUM = {"type": "number"}
OSM_FETCH = _fn("osm_fetch", "Save the real roads, buildings, trees and lamps inside a small box "
                "(under about 3 km) to game/data/osm/<name>.json, in metres.",
                {"name": _STR, "south": _NUM, "west": _NUM, "north": _NUM, "east": _NUM},
                ["name", "south", "west", "north", "east"])
BLENDER_RUN = _fn("blender_run", "Run your Blender script (under game/blender/) headless. .glb and "
                  ".png files it writes to OUT_DIR are saved.", {"script": _STR}, ["script"])
RESEARCH_NAMES = {s["function"]["name"] for s in RESEARCH}
MAX_WEB_CALLS = 40


def call_research(name, args):
    """Skill and web tools. Always returns text."""
    value = {k: str(v) for k, v in args.items() if isinstance(v, (str, int, float))}
    try:
        if name == "list_skills":
            return library.search(value.get("query", ""))
        if name == "read_skill":
            return library.read(value.get("name", ""), value.get("file", "SKILL.md"))
        if name == "fetch_url":
            return redact(web.fetch_url(value.get("url", "")))
        if name == "wiki_search":
            return redact(web.wiki_search(value.get("query", ""), value.get("lang", "en")))
        if name == "osm_search":
            return redact(web.osm_search(value.get("query", "")))
    except (web.WebError, OSError, ValueError) as exc:
        return f"error: {exc}"
    return f"error: unknown tool '{name}'"


class Workspace:
    def __init__(self, root, scopes, limits, changed=None):
        self.root = os.path.realpath(root)
        self.scopes = scopes
        self.limits = limits
        self.changed = set(changed or [])   # everything changed on the task branch
        self.written_now = set()            # changed during this run

    def list_files(self, path="."):
        rel, full = policy.resolve(self.root, path)
        policy.check_read(rel)
        if not os.path.isdir(full):
            return "not a folder"
        found = []
        for base, dirs, files in os.walk(full):
            dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
            for name in sorted(files):
                if name.endswith((".uid", ".import")):
                    continue
                file = os.path.join(base, name)
                if os.path.islink(file):
                    continue
                found.append(f"{os.path.relpath(file, self.root)}  ({os.path.getsize(file)} bytes)")
                if len(found) >= 400:
                    return "\n".join(found) + "\n... list cut at 400 files; narrow the path"
        return "\n".join(found) or "(empty)"

    def _text(self, path):
        rel, full = policy.resolve(self.root, path)
        policy.check_read(rel)
        if not os.path.isfile(full):
            raise policy.PathError(f"file not found: {rel}")
        if os.path.getsize(full) > 2_000_000:
            raise policy.PathError("file is too large")
        with open(full, "rb") as fh:
            data = fh.read()
        if b"\x00" in data[:8000]:
            raise policy.PathError("binary file")
        return rel, full, data.decode("utf-8", "replace")

    def read_file(self, path, start_line=1, end_line=0):
        rel, _, text = self._text(path)
        lines = text.splitlines()
        start = max(int(start_line or 1), 1)
        end = int(end_line or 0) or start + MAX_READ_LINES - 1
        end = min(end, start + MAX_READ_LINES - 1, len(lines))
        out, size = [], 0
        for number in range(start, end + 1):
            row = f"{number}\t{lines[number - 1]}"
            size += len(row) + 1
            if size > MAX_READ_CHARS:
                end = number - 1
                break
            out.append(row)
        return f"{rel} lines {start}-{end} of {len(lines)}\n" + "\n".join(out)

    def search(self, query, path="."):
        if not query:
            return "empty query"
        rel, full = policy.resolve(self.root, path)
        policy.check_read(rel)
        files = [full] if os.path.isfile(full) else []
        for base, dirs, names in os.walk(full):
            dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
            files += [os.path.join(base, n) for n in sorted(names)]
        hits = []
        for file in files:
            relative = os.path.relpath(file, self.root)
            if os.path.islink(file) or policy.is_secret_name(relative) or os.path.getsize(file) > 600_000:
                continue
            with open(file, "rb") as fh:
                data = fh.read()
            if b"\x00" in data[:8000]:
                continue
            for number, line in enumerate(data.decode("utf-8", "replace").splitlines(), 1):
                if query.lower() in line.lower():
                    hits.append(f"{relative}:{number}: {line.strip()[:200]}")
                    if len(hits) >= MAX_MATCHES:
                        return "\n".join(hits) + "\n... more matches not shown"
        return "\n".join(hits) or "no matches"

    def _store(self, rel, full, content):
        if len(content.encode()) > self.limits["max_file_bytes"]:
            raise policy.PathError(f"file would exceed {self.limits['max_file_bytes']} bytes")
        if find_secrets(content):
            raise policy.PathError("the content looks like it contains a secret")
        if rel not in self.changed and len(self.changed) >= self.limits["max_files_per_task"]:
            raise policy.PathError("too many files changed for one task")
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="") as fh:
            fh.write(content)
        self.changed.add(rel)
        self.written_now.add(rel)

    def store_generated(self, path, data):
        """A binary file produced by a tool (never directly by the model)."""
        rel, full = policy.resolve(self.root, path)
        policy.check_generated(rel)
        if rel not in self.changed and len(self.changed) >= self.limits["max_files_per_task"]:
            raise policy.PathError("too many files changed for one task")
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "wb") as fh:
            fh.write(data)
        self.changed.add(rel)
        self.written_now.add(rel)
        return rel

    def write_file(self, path, content):
        rel, full = policy.resolve(self.root, path)
        policy.check_write(rel, self.scopes)
        self._store(rel, full, content)
        return f"wrote {rel} ({len(content.splitlines())} lines)"

    def replace_in_file(self, path, old_text, new_text):
        rel, full = policy.resolve(self.root, path)
        policy.check_write(rel, self.scopes)
        with open(full, "r", encoding="utf-8", newline="") as fh:  # keep line endings
            text = fh.read()
        count = text.count(old_text) if old_text else 0
        if count != 1:
            return f"error: old_text occurs {count} times; it must occur exactly once"
        self._store(rel, full, text.replace(old_text, new_text))
        return f"edited {rel}"


def parse_arguments(raw):
    if isinstance(raw, dict):
        return raw
    value = json.loads(raw or "{}")
    if not isinstance(value, dict):
        raise ValueError("arguments must be a JSON object")
    return value


def call_workspace(workspace, name, args):
    """File tools. Always returns text; errors are shown to the model."""
    methods = {"list_files": ("path",), "read_file": ("path", "start_line", "end_line"),
               "search": ("query", "path"), "write_file": ("path", "content"),
               "replace_in_file": ("path", "old_text", "new_text")}
    if name not in methods:
        return f"error: unknown tool '{name}'"
    kwargs = {k: v for k, v in args.items() if k in methods[name]}
    for key in ("path", "query", "content", "old_text", "new_text"):
        if key in kwargs and not isinstance(kwargs[key], str):
            return f"error: '{key}' must be a string"
    try:
        return redact(getattr(workspace, name)(**kwargs))
    except (policy.PathError, OSError, TypeError, ValueError) as exc:
        return f"error: {exc}"
