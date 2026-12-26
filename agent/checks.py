"""Automatic checks for the game. They run on a throwaway copy inside the sandbox and
are compared with the same checks on the untouched base version."""
import collections
import json
import os
import re
import shutil

from .util import find_secrets

HERE = os.path.dirname(os.path.abspath(__file__))
# Driver names contain spaces ("K. NADIR").
SIM_LINE = re.compile(r"^SIM .+? finished=true\b", re.M)
ERROR_LINE = re.compile(r"^\s*(SCRIPT ERROR|ERROR|Parse Error|SHADER ERROR)\b.*")
TIMEOUTS = {"import": 420, "lint": 180, "test": 120, "sim": 300}
MAX_TEST_SCRIPTS = 20


def error_counts(output):
    """Error messages with line numbers and ids removed, so that edits which only
    move lines do not look like new errors."""
    counts = collections.Counter()
    lines = output.splitlines()
    for i, line in enumerate(lines):
        if not ERROR_LINE.match(line):
            continue
        where = ""
        if i + 1 < len(lines) and lines[i + 1].strip().startswith("at:"):
            where = lines[i + 1].strip()
        key = f"{line.strip()} {where}"
        key = re.sub(r":\d+\)", ")", key)
        key = re.sub(r"0x[0-9a-f]+|\b\d+\b", "N", key)
        counts[key[:300]] += 1
    return counts


def new_errors(before, after):
    out = []
    for key, count in after.items():
        base = before.get(key, 0)
        # Known messages (missing downloaded assets) may vary a little in number.
        if base == 0 or count > base * 2 + 5:
            out.append(f"{key} (x{count}, was x{base})")
    return out


class Runner:
    """Runs the Godot steps for one source tree."""

    def __init__(self, sandbox, tree, folder="game"):
        self.sandbox = sandbox
        self.tree = tree
        self.folder = folder

    def run(self, run_sim=True):
        game = os.path.join(self.tree, self.folder)
        work = self.sandbox.prepare_dir()
        try:
            shutil.copytree(game, os.path.join(work, self.folder), symlinks=True,
                            ignore=shutil.ignore_patterns(".godot"))
            shutil.copy(os.path.join(HERE, "godot_lint.gd"),
                        os.path.join(work, self.folder, "_agent_lint.gd"))
            self.sandbox.open_permissions(work)
            result = {"tests": {}}
            godot = self.sandbox.godot
            base = ["--headless", "--path", self.folder]
            code, out = godot(work, base + ["--import"], TIMEOUTS["import"])
            result["import"] = {"code": code, "errors": error_counts(out)}
            code, out = godot(work, base + ["-s", "res://_agent_lint.gd"], TIMEOUTS["lint"])
            result["lint"] = {"ok": code == 0 and "AGENT LINT OK" in out,
                              "errors": error_counts(out), "tail": out[-4000:]}
            test_dir = os.path.join(game, "tests")
            names = sorted(n for n in (os.listdir(test_dir) if os.path.isdir(test_dir) else [])
                           if n.startswith("test_") and n.endswith(".gd"))
            for name in names[:MAX_TEST_SCRIPTS]:
                code, out = godot(work, base + ["-s", "res://tests/" + name], TIMEOUTS["test"])
                ok = code == 0 and "TEST OK" in out and "SCRIPT ERROR" not in out
                result["tests"][name] = {"ok": ok, "code": code, "tail": out[-3000:]}
            # A project that does not compile never quits the simulation: skip it.
            if run_sim and result["lint"]["ok"] and _has_sim(game):
                code, out = godot(work, base + ["--", "--sim"], TIMEOUTS["sim"])
                result["sim"] = {"code": code, "finished": len(SIM_LINE.findall(out)),
                                 "errors": error_counts(out), "tail": out[-3000:]}
            return result
        finally:
            self.sandbox.remove(work)


def _has_sim(game):
    try:
        with open(os.path.join(game, "scripts", "main.gd"), encoding="utf-8") as fh:
            return '"--sim"' in fh.read()
    except OSError:
        return False


def static_checks(tree, changed):
    """Checks that need no engine."""
    problems = []
    for rel in changed:
        path = os.path.join(tree, rel)
        if not os.path.isfile(path):
            continue
        if rel.endswith((".glb", ".png")):
            continue
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        if rel.endswith(".py"):
            try:
                compile(text, rel, "exec")
            except SyntaxError as exc:
                problems.append(f"{rel}: Python syntax error on line {exc.lineno}: {exc.msg}")
        if rel.endswith(".json"):
            try:
                json.loads(text)
            except ValueError as exc:
                problems.append(f"{rel}: invalid JSON ({exc})")
        if find_secrets(text):
            problems.append(f"{rel}: contains something that looks like a secret")
        if re.search(r"^(<<<<<<<|>>>>>>>) ", text, re.M):
            problems.append(f"{rel}: contains merge conflict markers")
    return problems


class Checker:
    def __init__(self, tree, base_tree, sandbox_factory):
        self.tree = tree
        self.base_tree = base_tree
        self.sandbox_factory = sandbox_factory
        self._baseline = None

    def baseline(self):
        if self._baseline is None:
            self._baseline = Runner(self.sandbox_factory(), self.base_tree).run()
        return self._baseline

    def check_projects(self, changed, problems, ran):
        """New games live in projects/<name>/: each touched Godot project is loaded and tested."""
        names = sorted({p.split("/")[1] for p in changed if p.startswith("projects/") and p.count("/") > 1})
        for name in names[:4]:
            folder = f"projects/{name}"
            if not os.path.isfile(os.path.join(self.tree, folder, "project.godot")):
                continue
            now = Runner(self.sandbox_factory(), self.tree, folder).run()
            ran.append(f"godot load of {folder}")
            if not now["lint"]["ok"]:
                problems.append(f"{folder}: lint failed:\n" + now["lint"]["tail"])
            for test, res in now["tests"].items():
                ran.append(f"test {folder}/{test}")
                if not res["ok"]:
                    problems.append(f"{folder}: test {test} failed (exit {res['code']}):\n{res['tail']}")

    def check(self, changed):
        """Return {ok, problems, ran, summary}."""
        problems = static_checks(self.tree, changed)
        ran = ["static (json, secrets, conflict markers)"]
        self.check_projects(changed, problems, ran)
        has_game = os.path.isfile(os.path.join(self.tree, "game", "project.godot"))
        if not has_game:
            note = "no Godot project in game/" + ("" if len(ran) > 1 else ": nothing was executed")
            return _report(problems, ran, note)
        base = self.baseline()
        now = Runner(self.sandbox_factory(), self.tree).run()

        ran.append("godot import + load every script and shader")
        if not base["lint"]["ok"]:
            # Never report success when the engine itself could not be verified.
            problems.append("checks could not run: the base version itself fails to load "
                            "(engine or environment problem):\n" + base["lint"]["tail"])
        elif not now["lint"]["ok"]:
            problems.append("lint failed:\n" + now["lint"]["tail"])
        for step in ("import", "lint"):
            fresh = new_errors(base[step]["errors"], now[step]["errors"])
            problems += [f"new error during {step}: {e}" for e in fresh[:8]]

        for name, res in now["tests"].items():
            ran.append(f"test {name}")
            if not res["ok"]:
                problems.append(f"test {name} failed (exit {res['code']}):\n{res['tail']}")
        missing = set(base["tests"]) - set(now["tests"])
        problems += [f"test {name} was removed" for name in sorted(missing)]

        note = ""
        if "sim" in base and base["sim"]["finished"] == 0:
            problems.append("the simulation of the base version finished no car; "
                            "it cannot be used as a test:\n" + base["sim"]["tail"])
        elif "sim" in base:
            if not now["lint"]["ok"]:
                pass  # already reported; the simulation was skipped
            elif "sim" not in now:
                problems.append("the race simulation entry point (--sim) disappeared")
            else:
                ran.append("headless race simulation")
                note = (f"cars that finished: {now['sim']['finished']} "
                        f"(base version: {base['sim']['finished']})")
                if now["sim"]["finished"] < base["sim"]["finished"]:
                    problems.append("fewer cars finish the simulation; " + note + "\n"
                                    + now["sim"]["tail"])
                fresh = new_errors(base["sim"]["errors"], now["sim"]["errors"])
                problems += [f"new error in simulation: {e}" for e in fresh[:8]]
        return _report(problems, ran, note)


class PyChecker:
    """For tasks on the agent itself: its unit tests, inside the sandbox."""

    def __init__(self, tree, sandbox_factory):
        self.tree = tree
        self.sandbox_factory = sandbox_factory

    def check(self, changed):
        problems = static_checks(self.tree, changed)
        sandbox = self.sandbox_factory()
        work = sandbox.prepare_dir()
        try:
            shutil.copytree(os.path.join(self.tree, "agent"), os.path.join(work, "agent"),
                            symlinks=True, ignore=shutil.ignore_patterns("__pycache__"))
            sandbox.open_permissions(work)
            code, out = sandbox.run(work, ["python3", "-m", "unittest", "discover", "-s",
                                           "agent/tests", "-t", "."], 300)
        finally:
            sandbox.remove(work)
        if code != 0:
            problems.append("unit tests failed:\n" + out[-4000:])
        return _report(problems, ["static", "python unit tests of the agent"], "")


def _report(problems, ran, note):
    lines = ["CHECKS PASSED" if not problems else f"CHECKS FAILED ({len(problems)} problems)",
             "ran: " + ", ".join(ran)]
    if note:
        lines.append(note)
    lines += [f"- {p}" for p in problems]
    return {"ok": not problems, "problems": problems, "ran": ran, "note": note,
            "summary": "\n".join(lines)[:8000]}
