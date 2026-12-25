"""Runs project code (which the model may have written) with no network, no
environment variables, no secrets and an unprivileged user."""
import os
import shutil
import subprocess
import tempfile
import uuid

from .util import AgentError

OUTPUT_LIMIT = 400_000
DOCKER_IMAGE = "ubuntu:24.04"


def _sudo():
    return [] if os.geteuid() == 0 else ["sudo", "-n"]


def _quiet(cmd, timeout=600):
    try:
        return subprocess.run(cmd, capture_output=True, timeout=timeout).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def pick_backend(requested=None):
    requested = requested or os.environ.get("AGENT_SANDBOX", "auto")
    if requested in ("auto", "docker"):
        if shutil.which("docker") and _quiet(["docker", "info"], 30) and (
                _quiet(["docker", "image", "inspect", DOCKER_IMAGE], 30)
                or _quiet(["docker", "pull", "-q", DOCKER_IMAGE])):
            return "docker"
        if requested == "docker":
            raise AgentError("docker was requested but is not usable")
    if requested in ("auto", "unshare"):
        if shutil.which("unshare") and shutil.which("setpriv") and _quiet(
                _sudo() + ["unshare", "-n", "-p", "-f", "--mount-proc", "true"], 30):
            return "unshare"
    # Never fall back to running untrusted code directly.
    raise AgentError("no isolation backend (docker or unshare) is available")


class Sandbox:
    def __init__(self, backend=None, godot_bin=None):
        self.backend = backend or pick_backend()
        godot_bin = godot_bin or os.environ.get("GODOT_BIN", "")
        self.godot_bin = os.path.realpath(godot_bin) if godot_bin else ""

    def prepare_dir(self):
        """A throwaway directory the unprivileged user can use."""
        path = tempfile.mkdtemp(prefix="agent-sbx-")
        os.chmod(path, 0o777)
        return path

    def open_permissions(self, path):
        for root, dirs, files in os.walk(path):
            os.chmod(root, 0o777)
            for name in files:
                full = os.path.join(root, name)
                if not os.path.islink(full):
                    os.chmod(full, 0o666)

    def remove(self, path):
        if not path or not os.path.basename(path).startswith("agent-sbx-"):
            return
        shutil.rmtree(path, ignore_errors=True)
        if os.path.exists(path):  # files owned by the sandbox user
            subprocess.run(_sudo() + ["rm", "-rf", "--", path], capture_output=True)

    def godot(self, workdir, args, timeout):
        """Run Godot with `workdir` as current directory. Returns (exit code, output)."""
        if not self.godot_bin or not os.path.isfile(self.godot_bin):
            raise AgentError("GODOT_BIN does not point to a Godot binary")
        if self.backend == "docker":
            return self._docker(workdir, args, timeout)
        return self._unshare(workdir, [self.godot_bin] + args, timeout)

    def run(self, workdir, argv, timeout):
        """Run a command in the unshare sandbox (used by tests)."""
        return self._unshare(workdir, argv, timeout)

    def _unshare(self, workdir, argv, timeout):
        home = self.prepare_dir()
        cmd = _sudo() + [
            "unshare", "-n", "-p", "-f", "--kill-child", "--mount-proc", "--",
            "setpriv", "--reuid=65534", "--regid=65534", "--clear-groups", "--no-new-privs",
            "env", "-i", f"HOME={home}", "PATH=/usr/bin:/bin",
            "timeout", "-k", "5", str(int(timeout)),
        ] + argv
        try:
            return self._capture(cmd, workdir, timeout + 30)
        finally:
            self.remove(home)

    def _docker(self, workdir, args, timeout):
        name = "agent-" + uuid.uuid4().hex[:12]
        godot_dir = os.path.dirname(self.godot_bin)
        cmd = [
            "docker", "run", "--rm", "--name", name, "--network", "none", "--read-only",
            "--cap-drop", "ALL", "--security-opt", "no-new-privileges",
            "--pids-limit", "512", "--memory", "4g", "--user", "65534:65534",
            "-e", "HOME=/tmp", "--tmpfs", "/tmp:rw,exec,size=1g",
            "-v", f"{workdir}:/work", "-v", f"{godot_dir}:/opt/godot:ro", "-w", "/work",
            DOCKER_IMAGE, "timeout", "-k", "5", str(int(timeout)),
            "/opt/godot/" + os.path.basename(self.godot_bin),
        ] + args
        try:
            return self._capture(cmd, workdir, timeout + 60)
        finally:
            subprocess.run(["docker", "rm", "-f", name], capture_output=True)

    def _capture(self, cmd, workdir, hard_timeout):
        with tempfile.TemporaryFile() as out:
            try:
                code = subprocess.run(cmd, cwd=workdir, stdin=subprocess.DEVNULL, stdout=out,
                                      stderr=subprocess.STDOUT, env={"PATH": os.environ.get(
                                          "PATH", "/usr/bin:/bin")},
                                      timeout=hard_timeout).returncode
            except subprocess.TimeoutExpired:
                code = 124
            size = out.tell()
            out.seek(0)
            data = out.read(OUTPUT_LIMIT)
            if size > OUTPUT_LIMIT:  # keep the end too: the summary is printed last
                out.seek(max(OUTPUT_LIMIT, size - OUTPUT_LIMIT // 2))
                data += b"\n...\n" + out.read()
        return code, data.decode("utf-8", "replace")
