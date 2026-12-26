"""Runs a Blender script written by the model: no network, no secrets, unprivileged.
Only .glb and .png files it writes into OUT_DIR come back."""
import os
import shutil

MAX_FILE = 8_000_000
MAX_TOTAL = 24_000_000
TIMEOUT = 600


def available(environ=None):
    path = (os.environ if environ is None else environ).get("BLENDER_BIN", "")
    return path if path and os.path.isfile(path) else ""


def run(sandbox, tree, script_rel, binary):
    """Returns (log tail, {file name: bytes})."""
    work = sandbox.prepare_dir()
    try:
        for folder in ("game/blender", "game/data", "projects"):
            source = os.path.join(tree, folder)
            if os.path.isdir(source):
                shutil.copytree(source, os.path.join(work, folder), symlinks=True)
        out = os.path.join(work, "out")
        os.makedirs(out)
        sandbox.open_permissions(work)
        code, text = sandbox.run(work, [
            "env", f"OUT_DIR={out}", binary, "--background", "--factory-startup",
            "--python-exit-code", "1", "--python", script_rel], TIMEOUT)
        files, total = {}, 0
        for name in sorted(os.listdir(out)):
            path = os.path.join(out, name)
            if os.path.islink(path) or not os.path.isfile(path) or not name.lower().endswith((".glb", ".png")):
                continue
            size = os.path.getsize(path)
            if size > MAX_FILE or total + size > MAX_TOTAL:
                text += f"\n{name} is too large and was dropped ({size} bytes)"
                continue
            total += size
            with open(path, "rb") as fh:
                files[name] = fh.read()
        return f"exit code {code}\n" + text[-6000:], files
    finally:
        sandbox.remove(work)
