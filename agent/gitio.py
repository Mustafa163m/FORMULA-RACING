"""Small git helpers. Git is only ever called by the trusted agent code."""
import base64
import os
import subprocess
import tempfile

from .util import AgentError, redact


def git(repo, *args, env=None, check=True, data=None, auth=False):
    cmd = ["git", "-C", repo, "-c", "core.hooksPath=/dev/null", "-c", "core.quotepath=false"]
    token = os.environ.get("GITHUB_TOKEN", "")
    if auth and token:  # only needed for private repositories
        basic = base64.b64encode(f"x-access-token:{token}".encode()).decode()
        cmd += ["-c", f"http.https://github.com/.extraheader=AUTHORIZATION: basic {basic}"]
    result = subprocess.run(cmd + list(args), capture_output=True, input=data,
                            env={**os.environ, **(env or {})})
    if check and result.returncode != 0:
        raise AgentError(redact(f"git {args[0]} failed: {result.stderr.decode(errors='replace')[-600:]}"))
    return result


def fetch_branch(repo, branch, auth=False):
    """Return the commit id of origin/<branch>, or '' when the branch does not exist."""
    listed = git(repo, "ls-remote", "--heads", "origin", f"refs/heads/{branch}", auth=auth)
    if not listed.stdout.strip():
        return ""
    git(repo, "fetch", "--no-tags", "origin", f"+refs/heads/{branch}:refs/remotes/origin/{branch}",
        auth=auth)
    return git(repo, "rev-parse", f"refs/remotes/origin/{branch}").stdout.decode().strip()


def show(repo, commit, path):
    result = git(repo, "show", f"{commit}:{path}", check=False)
    return result.stdout.decode("utf-8", "replace") if result.returncode == 0 else None


def commit_files(repo, parent, files, message, author):
    """Build a commit from {path: bytes} on top of parent (or as a root commit)
    without touching any working tree. Returns the commit id, or '' if unchanged."""
    with tempfile.TemporaryDirectory() as tmp:
        env = {"GIT_INDEX_FILE": os.path.join(tmp, "index"),
               "GIT_AUTHOR_NAME": author, "GIT_COMMITTER_NAME": author,
               "GIT_AUTHOR_EMAIL": f"{author}@users.noreply.github.com",
               "GIT_COMMITTER_EMAIL": f"{author}@users.noreply.github.com"}
        if parent:
            git(repo, "read-tree", parent, env=env)
        for path, content in sorted(files.items()):
            blob = git(repo, "hash-object", "-w", "--stdin", data=content).stdout.decode().strip()
            mode = "100644"
            if parent:
                old = git(repo, "ls-tree", parent, "--", path).stdout.decode().split()
                mode = old[0] if old and old[0] in ("100644", "100755") else mode
            git(repo, "update-index", "--add", "--cacheinfo", f"{mode},{blob},{path}", env=env)
        tree = git(repo, "write-tree", env=env).stdout.decode().strip()
        if parent and tree == git(repo, "rev-parse", f"{parent}^{{tree}}").stdout.decode().strip():
            return ""
        args = ["commit-tree", tree, "-m", message] + (["-p", parent] if parent else [])
        return git(repo, *args, env=env).stdout.decode().strip()


def merge(repo, ours, theirs, message, author):
    """A merge commit of two commits without a working tree, or '' on conflicts."""
    result = git(repo, "merge-tree", "--write-tree", "--no-messages", ours, theirs, check=False)
    if result.returncode != 0:
        return ""
    tree = result.stdout.decode().split()[0]
    env = {"GIT_AUTHOR_NAME": author, "GIT_COMMITTER_NAME": author,
           "GIT_AUTHOR_EMAIL": f"{author}@users.noreply.github.com",
           "GIT_COMMITTER_EMAIL": f"{author}@users.noreply.github.com"}
    return git(repo, "commit-tree", tree, "-p", ours, "-p", theirs, "-m", message,
               env=env).stdout.decode().strip()
