"""python3 -m agent <prepare|work|publish|status> (see agent/GUIDE.md)."""
import argparse
import json
import os
import sys

from . import config, gitio, publish, session
from .util import AgentError, log


def main(argv=None):
    parser = argparse.ArgumentParser(prog="agent")
    parser.add_argument("command", choices=["plan", "prepare", "work", "publish", "status"])
    parser.add_argument("--repo", default=".")
    parser.add_argument("--session", default="agent-session")
    parser.add_argument("--out", default="agent-out")
    parser.add_argument("--task", default="")
    parser.add_argument("--config", default=None)
    parser.add_argument("--slot", type=int, default=0)
    args = parser.parse_args(argv)
    try:
        cfg = config.load(args.config)
        if args.command == "plan":
            changed = os.environ.get("AGENT_CHANGED", "").split()
            picked = session.plan(os.path.abspath(args.repo), cfg, args.task.strip(), changed)
            line = json.dumps(picked, separators=(",", ":"))
            log(f"next wave: {line}")
            if os.environ.get("GITHUB_OUTPUT"):
                with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as fh:
                    fh.write(f"tasks={line}\nmore={'true' if picked else 'false'}\n")
        elif args.command == "prepare":
            changed = os.environ.get("AGENT_CHANGED", "").split()
            session.prepare(os.path.abspath(args.repo), os.path.abspath(args.session), cfg,
                            args.task.strip(), changed)
        elif args.command == "work":
            session.work(os.path.abspath(args.session), os.path.abspath(args.out), cfg, slot=args.slot)
        elif args.command == "publish":
            token, name = os.environ.get("GITHUB_TOKEN", ""), os.environ.get("GITHUB_REPOSITORY", "")
            github = publish.GitHub(token, name, os.environ.get("GITHUB_API_URL",
                                    "https://api.github.com")) if token and name else None
            again = publish.publish(os.path.abspath(args.repo), os.path.abspath(args.out), cfg, github)
            output = os.environ.get("GITHUB_OUTPUT")
            if output:
                with open(output, "a", encoding="utf-8") as fh:
                    fh.write(f"continue={'true' if again else 'false'}\n")
            log(f"continue={again}")
        else:
            repo = os.path.abspath(args.repo)
            head = gitio.fetch_branch(repo, session.STATE_BRANCH)
            names = gitio.git(repo, "ls-tree", "--name-only", head, "state/").stdout.decode().split() \
                if head else []
            for name in names:
                state = json.loads(gitio.show(repo, head, name))
                log(f"{state['task_id']}: {state['status']} rounds={state['rounds']} {state['pr_url']}")
            rosters = gitio.git(repo, "ls-tree", "--name-only", head, "team/").stdout.decode().split() \
                if head else []
            for name in rosters:
                roster = json.loads(gitio.show(repo, head, name))
                log(f"team {roster['project']}: {len(roster['agents'])} agents, "
                    f"{len(roster['tasks'])} tasks (see reports/{roster['project']}-team.md)")
            if not names:
                log("no task has run yet")
    except AgentError as exc:
        log(f"error: {exc}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
