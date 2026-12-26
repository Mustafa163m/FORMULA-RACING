"""Which paths the model may read and write. Used by the tools while the model works
and again by the publisher before anything is committed."""
import os

WRITE_EXTENSIONS = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".godot",
                    ".json", ".md", ".txt", ".cfg", ".csv"}
CODE_EXTENSIONS = {".py", ".js", ".ts", ".tsx", ".jsx", ".html", ".css", ".swift", ".kt",
                   ".java", ".c", ".cpp", ".h", ".rs", ".go", ".sql", ".svg", ".toml"}
# Binary files only the Blender tool can produce, and only in these folders.
GENERATED_EXTENSIONS = {".glb", ".png"}
GENERATED_DIRS = ("game/models/", "docs/renders/")
# Parts of the agent a self-improvement task may never change.
SELF_PROTECTED = {"agent/config.json", "agent/config.py", "agent/policy.py", "agent/sandbox.py",
                  "agent/publish.py", "agent/__main__.py", "agent/pool.py", "agent/providers.py"}
SELF_SCOPES = ("agent/",)
# Files that decide whether a change passes or how the app is signed and built.
WRITE_DENY_FILES = {"game/lint.gd", "game/export_presets.cfg"}
SECRET_SUFFIXES = (".pem", ".key", ".p12", ".p8", ".mobileprovision", ".keystore")


class PathError(ValueError):
    pass


def normalize(path):
    if not isinstance(path, str) or not path or "\x00" in path or "\\" in path:
        raise PathError("path must be a non-empty relative path using /")
    if path.startswith("/") or path.startswith("~") or ":" in path:
        raise PathError("absolute paths are not allowed")
    parts = [p for p in path.split("/") if p not in ("", ".")]
    if ".." in parts:
        raise PathError("'..' is not allowed")
    return "/".join(parts) or "."


def resolve(root, path):
    """Return (relative, absolute) and refuse symlinks anywhere along the way."""
    rel = normalize(path)
    current = os.path.realpath(root)
    if rel != ".":
        for part in rel.split("/"):
            current = os.path.join(current, part)
            if os.path.islink(current):
                raise PathError("symbolic links are not allowed")
    return rel, current


def is_secret_name(rel):
    name = rel.rsplit("/", 1)[-1].lower()
    return name == ".env" or name.startswith(".env.") or name.endswith(SECRET_SUFFIXES)


def check_read(rel):
    if rel == ".git" or rel.startswith(".git/"):
        raise PathError(".git is not readable")
    if is_secret_name(rel):
        raise PathError("secret files are not readable")


def is_generated(rel):
    return rel.startswith(GENERATED_DIRS) and os.path.splitext(rel)[1].lower() in GENERATED_EXTENSIONS


def check_generated(rel):
    if not is_generated(rel) or any(part.startswith(".") for part in rel.split("/")):
        raise PathError("generated files may only be .glb or .png under " + ", ".join(GENERATED_DIRS))


def check_self_write(rel):
    """For tasks of kind 'self': the agent's own code, minus the safety parts."""
    if any(part.startswith(".") for part in rel.split("/")) or is_secret_name(rel):
        raise PathError("hidden and secret files are not writable")
    if not rel.startswith(SELF_SCOPES) or rel.startswith("agent/tasks/"):
        raise PathError("a self task may only write under agent/")
    if rel.lower() in SELF_PROTECTED:
        raise PathError(f"{rel} is protected")
    if os.path.splitext(rel)[1].lower() not in {".py", ".md"}:
        raise PathError("only .py and .md files")


def check_write(rel, scopes):
    if rel == "." or any(part.startswith(".") for part in rel.split("/")):
        raise PathError("hidden files and folders are not writable")
    if scopes == list(SELF_SCOPES):
        return check_self_write(rel)
    if not any(rel.startswith(s) for s in scopes):
        raise PathError(f"writing is only allowed under: {', '.join(scopes)}")
    if rel.lower() in WRITE_DENY_FILES:
        raise PathError(f"{rel} is protected")
    if is_secret_name(rel):
        raise PathError("secret files are not writable")
    allowed = WRITE_EXTENSIONS
    if rel.startswith("projects/"):
        allowed = WRITE_EXTENSIONS | CODE_EXTENSIONS
    elif rel.startswith("game/blender/"):
        allowed = WRITE_EXTENSIONS | {".py"}
    if os.path.splitext(rel)[1].lower() not in allowed:
        raise PathError(f"file type not allowed; use one of {', '.join(sorted(WRITE_EXTENSIONS))}")
