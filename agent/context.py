"""What an agent is told before it starts: a map of the project, the team's shared
notes and the recent conversation with the owner. Cheaper than reading everything."""
import os

from .util import redact

SKIP = {".git", ".godot", "assets", "__pycache__"}
MAX_MAP_CHARS = 6000


def repo_map(root, folders=("game", "docs", "projects")):
    rows = []
    for folder in folders:
        for base, dirs, files in os.walk(os.path.join(root, folder)):
            dirs[:] = sorted(d for d in dirs if d not in SKIP)
            for name in sorted(files):
                path = os.path.join(base, name)
                if name.endswith((".uid", ".import")) or os.path.islink(path):
                    continue
                rel = os.path.relpath(path, root)
                if os.path.getsize(path) > 400_000 or not name.endswith((".gd", ".gdshader", ".md", ".godot", ".tscn", ".py")):
                    rows.append(f"{rel} ({os.path.getsize(path)} bytes)")
                    continue
                with open(path, encoding="utf-8", errors="replace") as fh:
                    lines = fh.read().splitlines()
                about = next((l.lstrip("# ").strip() for l in lines[:15] if l.startswith("##")), "")
                rows.append(f"{rel} ({len(lines)} lines) {about[:90]}".rstrip())
    text = "\n".join(rows)
    return text[:MAX_MAP_CHARS]


def extra(memory, history):
    """Text added to the system prompt."""
    parts = []
    if memory:
        parts.append("TEAM MEMORY (notes left by agents before you):\n"
                     + "\n".join("- " + note for note in memory[-25:]))
    if history:
        parts.append("EARLIER CONVERSATION with the owner:\n" + "\n".join(
            f"Owner: {h['asked'][:300]}\nAgent: {h['answered'][:600]}" for h in history[-4:]))
    return redact("\n\n" + "\n\n".join(parts)) if parts else ""
