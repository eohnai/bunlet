#!/usr/bin/env python3
"""Publish a local project result or wrap an explicitly supplied build or test command."""

import argparse
from datetime import datetime, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile
import uuid

ROOT = Path.home() / "Library/Application Support/NotchPet"
TARGET = ROOT / "developer-status.json"
LIMIT = 65_536
CHECKS = ("queued", "running", "passed", "failed", "cancelled")
REVIEWS = ("open", "approved", "changesRequested", "merged", "closed")
FIELDS = ("project", "kind", "name")


def valid(record):
    if not isinstance(record, dict) or not all(isinstance(record.get(k), str) for k in FIELDS):
        return False
    project, kind, name = (record[k] for k in FIELDS)
    if kind not in ("build", "tests", "ci", "pullRequest") or not project.startswith("/"):
        return False
    if not name.strip() or len(name.encode()) > 120 or len(project.encode()) >= 1024:
        return False
    if any(not c.isprintable() for c in project + name):
        return False
    if record.get("status") not in (REVIEWS if kind == "pullRequest" else CHECKS):
        return False
    if not isinstance(record.get("updatedAt"), str):
        return False
    datetime.strptime(record["updatedAt"], "%Y-%m-%dT%H:%M:%SZ")
    link = record.get("url")
    if link is None:
        return True
    suffix = "pull" if kind == "pullRequest" else "actions/runs"
    return isinstance(link, str) and len(link) <= 512 and re.fullmatch(
        rf"https://github\.com/[a-zA-Z0-9_-]+/[a-zA-Z0-9_.-]+/{suffix}/[1-9][0-9]*", link
    )


def existing():
    try:
        fd = os.open(TARGET, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return []
    with os.fdopen(fd, "rb") as source:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_size > LIMIT:
            raise ValueError
        content = source.read(LIMIT + 1)
    if len(content) > LIMIT:
        raise ValueError
    rows = json.loads(content)
    if not isinstance(rows, list) or len(rows) > 100 or not all(map(valid, rows)):
        raise ValueError
    return rows


def write(record, finishing):
    ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
    if ROOT.is_symlink() or ROOT.stat().st_uid != os.getuid():
        raise ValueError
    flags = os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK
    with os.fdopen(os.open(ROOT / ".developer-status.lock", flags, 0o600), "r+b") as lock:
        if not stat.S_ISREG(os.fstat(lock.fileno()).st_mode):
            raise ValueError
        fcntl.flock(lock, fcntl.LOCK_EX)
        rows = existing()
        other = []
        for row in rows:
            if any(row[key] != record[key] for key in FIELDS):
                other.append(row)
            elif finishing and row.get("run") != record["run"]:
                return
        rows = [record] + sorted(other, key=lambda r: r["updatedAt"], reverse=True)[:99]
        while True:
            data = json.dumps(rows, ensure_ascii=False, separators=(",", ":")).encode()
            if len(data) <= LIMIT:
                break
            rows.pop()
        with tempfile.NamedTemporaryFile(dir=ROOT, delete=False) as output:
            try:
                output.write(data)
                output.flush()
                os.replace(output.name, TARGET)
            finally:
                Path(output.name).unlink(missing_ok=True)


def publish(record, status, finishing=False):
    record["status"] = status
    record["updatedAt"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    try:
        if not valid(record):
            raise ValueError
        write(record, finishing)
        return True
    except (OSError, ValueError, RecursionError):
        print("Bunlet could not update developer status. Check the fields and existing status file.", file=sys.stderr)
        return False


def notify_failure():
    script = 'display notification "A project check failed. Open Bunlet Statistics for details." with title "Bunlet"'
    try:
        subprocess.run(["/usr/bin/osascript", "-e", script], timeout=5, check=True, capture_output=True)
    except (OSError, subprocess.SubprocessError):
        print("Could not display the failure notification.", file=sys.stderr)


def main():
    args = sys.argv[1:]
    separator = args.index("--") if "--" in args else len(args)
    command = args[separator + 1:]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=["build", "tests", "ci", "pullRequest"])
    parser.add_argument("--name", required=True)
    parser.add_argument("--project", default=os.getcwd())
    parser.add_argument("--status", choices=CHECKS + REVIEWS)
    parser.add_argument("--url")
    parser.add_argument("--notify-failure", action="store_true", help="Ask macOS to display a notification on failure")
    options = parser.parse_args(args[:separator])
    if bool(command) == bool(options.status) or (command and options.kind not in ("build", "tests")):
        parser.error("Supply --status, or use build or tests with -- followed by a command.")
    record = dict(project=os.path.abspath(options.project), kind=options.kind, name=options.name)
    if options.url:
        record["url"] = options.url
    if not command:
        if not publish(record, options.status):
            return 1
        if options.notify_failure and options.status == "failed":
            notify_failure()
        return 0
    record["run"] = uuid.uuid4().hex
    started = publish(record, "running")
    try:
        code = subprocess.run(command, check=False).returncode
    except KeyboardInterrupt:
        code = 130
    except FileNotFoundError:
        code = 127
    except OSError:
        code = 126
    if code < 0:
        code = 128 - code
    status = "cancelled" if code in (130, 143) else "passed" if code == 0 else "failed"
    if started:
        publish(record, status, finishing=True)
    if options.notify_failure and status == "failed":
        notify_failure()
    return code


if __name__ == "__main__":
    sys.exit(main())
