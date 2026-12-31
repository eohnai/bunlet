"""Start a test copy of Bunlet that cannot reach the person's own setup.

The app honors these settings in debug builds only, so a release build is refused before launch.
"""

from __future__ import annotations

from contextlib import contextmanager
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from typing import Iterator
import uuid

MARKER = b"BUNLET_VERIFY_DIR"
# Bunlet's launchers and the agent files its setup can edit. Only metadata is read.
PERSONAL_FILES = (
    "Library/Application Support/NotchPet/Launchers", ".codex/hooks.json", ".claude/settings.json",
    ".cursor/hooks.json", ".gemini/config/hooks.json", ".config/opencode/plugins/bunlet.js",
)


def executable(app: Path) -> Path:
    binary = app / "Contents/MacOS/NotchPet"
    if not binary.is_file():
        raise SystemExit(f"No Bunlet executable in {app}")
    if MARKER not in binary.read_bytes():
        raise SystemExit("This build has no verification mode and would use your own setup. Use a debug build.")
    return binary


def personal_setup() -> dict[str, tuple[int, int, int]]:
    """Identity, size and modification time of each file, without opening any of them."""
    found = {}
    for name in PERSONAL_FILES:
        path = Path.home() / name
        for item in [path, *(sorted(path.iterdir()) if path.is_dir() else [])]:
            if item.exists():
                info = item.lstat()
                found[str(item)] = (info.st_ino, info.st_size, info.st_mtime_ns)
    return found


@contextmanager
def isolated_folder() -> Iterator[Path]:
    """A private folder with a path short enough for the app's sockets."""
    folder = Path(tempfile.mkdtemp(prefix="bunlet-verify-", dir="/private/tmp"))
    try:
        yield folder
    finally:
        shutil.rmtree(folder, ignore_errors=True)


@contextmanager
def preferences() -> Iterator[str]:
    suite = "local.notchpet.verify." + uuid.uuid4().hex
    try:
        yield suite
    finally:
        subprocess.run(["/usr/bin/defaults", "delete", suite], capture_output=True)


def environment(folder: Path, suite: str) -> dict[str, str]:
    values = {key: value for key, value in os.environ.items() if key in {"PATH", "TMPDIR", "DEVELOPER_DIR", "HOME"}}
    values.update(BUNLET_VERIFY_DIR=str(folder), NOTCH_PET_PREFERENCES_SUITE=suite)
    return values


def stop(process: subprocess.Popen) -> None:
    """Stops only the copy that the caller started."""
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=10)
