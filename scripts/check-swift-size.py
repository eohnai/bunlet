"""Check physical lines and direct folder counts for tracked Swift files."""

from collections import Counter
import json
import os
from pathlib import Path
import subprocess
import sys


WARNING_LINES = 250
MAX_LINES = 300
FOLDER_LIMIT = 10
EXCEPTIONS = Path("scripts/swift-size-exceptions.json")


def report(level, path, message):
    if os.environ.get("GITHUB_ACTIONS") == "true":
        location = str(path).replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
        location = location.replace(":", "%3A").replace(",", "%2C")
        print(f"::{level} file={location}::{message}")
    else:
        print(f"{path}: {level}: {message}")


def main():
    root = Path(os.fsdecode(subprocess.check_output(["git", "rev-parse", "--show-toplevel"])).rstrip("\n"))
    ceilings = json.loads((root / EXCEPTIONS).read_text(encoding="utf-8"))
    if not isinstance(ceilings, dict) or any(type(n) is not int or n <= MAX_LINES for n in ceilings.values()):
        raise ValueError(f"{EXCEPTIONS} must map paths to integer ceilings above {MAX_LINES}")

    tracked = subprocess.check_output(
        ["git", "ls-files", "-z", "--", ":(glob)Sources/**/*.swift", ":(glob)Tests/**/*.swift"], cwd=root
    )
    folders = Counter()
    seen = set()
    errors = 0
    warnings = 0
    for name in sorted(set(filter(None, os.fsdecode(tracked).split("\0")))):
        path = root / name
        if path.is_symlink() or not path.is_file():
            continue
        seen.add(name)
        folders[Path(name).parent] += 1
        with path.open(encoding="utf-8") as source:
            lines = sum(1 for _ in source)
        ceiling = ceilings.get(name, MAX_LINES)
        if lines > ceiling:
            report("error", name, f"{lines} lines exceed the {ceiling}-line ceiling")
            errors += 1
        elif name in ceilings and lines < ceiling:
            action = "remove the exception" if lines <= MAX_LINES else f"lower the ceiling to {lines}"
            report("error", name, f"{lines} lines, below the {ceiling}-line ceiling; {action}")
            errors += 1
        elif lines > WARNING_LINES:
            detail = f"temporary ceiling {ceiling}" if name in ceilings else f"warning above {WARNING_LINES}"
            report("warning", name, f"{lines} lines ({detail})")
            warnings += 1

    for name in sorted(ceilings.keys() - seen):
        report("error", name, "exception has no tracked Swift file; remove it or update its path after a move")
        errors += 1
    for folder, count in sorted(folders.items()):
        if count > FOLDER_LIMIT:
            report("warning", folder, f"{count} direct Swift files (warning above {FOLDER_LIMIT})")
            warnings += 1
    print(f"Swift files checked: {len(seen)}. Warnings: {warnings}. Errors: {errors}.")
    return int(errors != 0)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Swift size check failed: {error}")
