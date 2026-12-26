"""A second look before work is accepted: the model reviews its own diff with a
fresh conversation."""
import difflib
import os

from . import tools

MAX_DIFF_CHARS = 30000

SCHEMA = tools._fn("review", "Give your verdict on the change.",
                   {"verdict": {"type": "string", "enum": ["approve", "changes"]},
                    "problems": {"type": "string"}}, ["verdict"])

SYSTEM = """You are a strict senior reviewer of a Godot 4 racing game. You see a task and \
a diff written by another engineer. Automatic checks already passed. Ask for changes only \
for real defects: the task is not actually done, a logic bug, broken behaviour, a test that \
proves nothing, or destructive rewrites. Style is not a reason. Answer with the review tool."""


def diff(base_tree, work_tree, paths):
    out = []
    for rel in paths:
        texts = []
        for tree in (base_tree, work_tree):
            path = os.path.join(tree, rel)
            if os.path.isfile(path):
                with open(path, encoding="utf-8", errors="replace") as fh:
                    texts.append(fh.read().splitlines())
            else:
                texts.append([])
        out += difflib.unified_diff(texts[0], texts[1], "a/" + rel, "b/" + rel, lineterm="", n=4)
    return "\n".join(out)[:MAX_DIFF_CHARS]


def messages(task, change):
    return [{"role": "system", "content": SYSTEM},
            {"role": "user", "content": f"TASK:\n{task.body}\n\nDIFF:\n{change}"}]
