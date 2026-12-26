"""Task files: agent/tasks/<id>.md, optionally starting with a --- header."""
import hashlib
import os
import re

from .util import AgentError

ID_PATTERN = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_\-]{0,63}$")
HEADER_KEYS = {"base", "scope", "max_rounds", "max_rounds_per_run", "status", "title", "provider", "kind", "min_agents", "tools"}
FINAL = {"done", "done_unverified", "blocked", "failed", "stopped_limit", "conflict"}


class Task:
    def __init__(self, task_id, header, body, digest):
        self.id = task_id
        self.header = header
        self.body = body
        self.hash = digest
        self.team = ""   # set for tasks given by a manager
        self.role = ""
        self.order = (0, False)
        self.title = header.get("title") or next(
            (l.lstrip("# ").strip() for l in body.splitlines() if l.strip()), task_id)[:80]


def parse(task_id, text):
    if not ID_PATTERN.match(task_id):
        raise AgentError(f"task file name '{task_id}' must use English letters, digits, - or _")
    header, body = {}, text.lstrip("\ufeff")
    lines = body.splitlines()
    if lines and lines[0].strip() == "---":
        for end in range(1, len(lines)):
            if lines[end].strip() == "---":
                for line in lines[1:end]:
                    if not line.strip() or line.lstrip().startswith("#"):
                        continue
                    key, sep, value = line.partition(":")
                    if not sep or key.strip() not in HEADER_KEYS:
                        raise AgentError(f"{task_id}: unknown header line '{line.strip()}'")
                    header[key.strip()] = value.strip()
                body = "\n".join(lines[end + 1:])
                break
    body = body.strip()
    if not body:
        raise AgentError(f"{task_id}: the task has no description")
    return Task(task_id, header, body, hashlib.sha256(text.encode()).hexdigest()[:16])


def load_all(folder):
    tasks, problems = {}, []
    for name in sorted(os.listdir(folder) if os.path.isdir(folder) else []):
        if not name.endswith(".md") or name.lower() == "readme.md":
            continue
        try:
            with open(os.path.join(folder, name), encoding="utf-8") as fh:
                tasks[name[:-3]] = parse(name[:-3], fh.read())
        except (AgentError, UnicodeDecodeError, OSError) as exc:
            problems.append(str(exc))
    return tasks, problems


def select(tasks, states, requested="", changed=()):
    """Pick one task. `states` maps id -> saved state."""
    if requested:
        task = tasks.get(requested)
        if task is None:
            raise AgentError(f"there is no task file agent/tasks/{requested}.md")
        return task

    def open_(task):
        state = states.get(task.id)
        if task.header.get("status") in ("paused", "cancelled"):
            return False
        return not state or state.get("task_hash") != task.hash or state.get("status") not in FINAL

    for task_id in changed:
        if task_id in tasks and open_(tasks[task_id]):
            return tasks[task_id]
    for task_id in tasks:  # task files by name, then team tasks in assignment order
        if open_(tasks[task_id]):
            return tasks[task_id]
    return None
