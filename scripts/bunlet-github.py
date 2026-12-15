#!/usr/bin/env python3
"""Snapshot one GitHub pull request and its current head's Actions runs for Bunlet."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys


def query(*args):
    result = subprocess.run(["gh", *args], capture_output=True, check=True, timeout=20)
    return json.loads(result.stdout)


def records(repo, number):
    pr = query("pr", "view", str(number), "--repo", repo, "--json", "state,reviewDecision,headRefOid,url")
    sha = pr["headRefOid"]
    if not re.fullmatch(r"[0-9a-f]{40}", sha):
        raise ValueError
    state = {"MERGED": "merged", "CLOSED": "closed", "OPEN": "open"}[pr["state"]]
    if state == "open":
        state = {"APPROVED": "approved", "CHANGES_REQUESTED": "changesRequested"}.get(pr.get("reviewDecision"), state)
    runs = query("run", "list", "--repo", repo, "--commit", sha, "--limit", "30",
                 "--json", "workflowName,status,conclusion,url,number,attempt")
    result = [("pullRequest", f"#{number}", state, pr["url"])]
    seen = set()
    for run in sorted(runs, key=lambda item: (item["number"], item["attempt"]), reverse=True):
        name = run["workflowName"]
        if name in seen:
            continue
        seen.add(name)
        if run["status"] == "completed":
            status = {"success": "passed", "failure": "failed", "timed_out": "failed",
                      "cancelled": "cancelled", "startup_failure": "failed"}.get(run["conclusion"])
        else:
            status = {"in_progress": "running", "queued": "queued", "waiting": "queued",
                      "pending": "queued", "requested": "queued"}.get(run["status"])
        if status:
            result.append(("ci", f"#{number} · {sha[:7]} · {name}", status, run["url"]))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", help="GitHub owner/repository")
    parser.add_argument("number", type=int)
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_-]*/[A-Za-z0-9_][A-Za-z0-9_.-]*", args.repo) or args.number < 1:
        parser.error("Supply an owner/repository and a positive PR number.")
    try:
        helper = Path(__file__).with_name("bunlet-status.py")
        for kind, name, status, url in records(args.repo, args.number):
            subprocess.run([sys.executable, str(helper), kind, "--name", name, "--status", status, "--url", url],
                           check=True)
    except (OSError, subprocess.SubprocessError, ValueError, TypeError, KeyError):
        print("Could not refresh Bunlet. Check GitHub CLI access, the PR number and local status file.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
