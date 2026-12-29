#!/usr/bin/env python3
"""Drive a real copy of Bunlet through the island with fictional sessions.

Opens each page, answers one question, checks the app's state after every step and saves
screenshots. Your own Bunlet can keep running. Do not click while the check runs, because a
click outside the island closes it.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import uuid

sys.dont_write_bytecode = True
import isolated_app

ROOT = Path(__file__).resolve().parents[1]
TEMPORARY = Path(os.environ.get("TMPDIR", "/private/tmp"))
PAGES = ("tokens", "system", "awake", "sessions")
SESSIONS = (("claude", "fictional-claude", "Add a dark theme"), ("codex", "fictional-codex", "Fix the login test"))
CHOICE = "Lisbon"


def build() -> Path:
    """Uses its own folder, because rebuilding the usual one would replace a running copy."""
    version = subprocess.run(["swift", "--version"], capture_output=True, check=True).stdout
    # One Swift version cannot read another's build files.
    folder = TEMPORARY / ("bunlet-verify-build-" + hashlib.sha256(version).hexdigest()[:8])
    result = subprocess.run(["bash", str(ROOT / "scripts/run.sh"), "--build-only"], stdout=subprocess.PIPE, text=True,
                            env={**os.environ, "BUNLET_BUILD_DIRECTORY": str(folder),
                                 "BUNLET_BUILD_CONFIGURATION": "debug"})
    if result.returncode:
        raise SystemExit("The build failed.")
    return Path(result.stdout.strip().splitlines()[-1])


class Island:
    def __init__(self, process: subprocess.Popen, folder: Path, artifacts: Path | None) -> None:
        self.process = process
        self.folder = folder
        self.artifacts = artifacts
        self.sent = 0
        self.captures = 0

    def state(self) -> dict | None:
        try:
            return json.loads((self.folder / "state.json").read_text())
        except FileNotFoundError:
            return None

    def wait(self, step: str, seconds: float = 10, **expected: object) -> dict:
        deadline = time.monotonic() + seconds
        state = None
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                raise AssertionError(f"{step}: Bunlet exited with {self.process.returncode}")
            state = self.state()
            if state and state["command"] == self.sent:
                if state.get("error"):
                    raise AssertionError(f"{step}: {state['error']}")
                if all(state["island"].get(key) == value for key, value in expected.items()):
                    return state
            time.sleep(0.05)
        raise AssertionError(f"{step}: expected {expected}, last state was {state}")

    def send(self, action: str, **values: object) -> None:
        self.sent += 1
        draft = self.folder / "command.tmp"
        draft.write_text(json.dumps({"id": self.sent, "action": action, **values}))
        draft.rename(self.folder / "command.json")

    def step(self, name: str, action: str, values: dict | None = None, **expected: object) -> None:
        self.send(action, **(values or {}))
        self.wait(name, **expected)
        self.passed(name)

    def passed(self, name: str) -> None:
        if self.artifacts:
            time.sleep(0.4)  # The outline finishes its animation after the state changes.
            self.captures += 1
            file = self.artifacts / f"{self.captures:02}-{name.replace(' ', '-')}.png"
            self.send("capture")
            self.wait(name + " screenshot")
            shutil.move(self.folder / "capture.png", file)
        print("PASS", name, flush=True)


def deliver(folder: Path, session: tuple[str, str, str]) -> None:
    agent, identity, prompt = session
    event = {"version": 1, "event_id": str(uuid.uuid4()), "agent": agent, "session_id": identity,
             "hook_event_name": "UserPromptSubmit", "observed_at_ms": int(time.time() * 1000),
             "turn_id": identity + "-turn", "cwd": "/fictional/" + identity, "prompt_preview": prompt}
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(5)
        client.connect(str(folder / "socket/events-v1.sock"))
        client.sendall(json.dumps(event).encode() + b"\n")


class Question:
    """Holds one fictional question open, as the question tool's helper does."""

    def __init__(self, folder: Path) -> None:
        self.identity = str(uuid.uuid4()).upper()
        self.client = socket.socket(socket.AF_UNIX)
        self.client.settimeout(10)
        self.client.connect(str(folder / "socket/actions-v1.sock"))
        self.client.sendall(b'{"bunletQuestion":"codex"}\n')
        self.stream = self.client.makefile("rb")
        ready = self.stream.readline()
        assert b"ready" in ready, "question access was refused"
        self.write({"version": 1, "id": self.identity, "provider": "codex", "sessionID": "mcp:" + self.identity,
                    "toolName": "ask_user", "kind": "question", "capturedAtMs": int(time.time() * 1000),
                    "questions": [{"question": "Which city should the sample use?", "header": "City",
                                   "multiSelect": False,
                                   "options": [{"label": "Oslo", "description": "A northern sample"},
                                               {"label": CHOICE, "description": "A southern sample"}]}]})

    def write(self, value: dict) -> None:
        self.client.sendall(json.dumps(value).encode() + b"\n")

    def receive(self) -> None:
        decision = json.loads(self.stream.readline())
        assert decision["requestID"] == self.identity and decision["choice"] == "answer", "wrong reply"
        assert [answer["answer"] for answer in decision["answers"]] == [CHOICE], "wrong answer"
        self.write({"version": 1, "requestID": self.identity, "decisionID": decision["decisionID"],
                    "wroteProviderOutput": True})

    def close(self) -> None:
        self.stream.close()
        self.client.close()


def exercise(island: Island) -> None:
    state = island.wait("launch", seconds=30, expanded=False)
    assert state["pid"] == island.process.pid, "the state came from another copy"
    island.step("open", "open", expanded=True, page="sessions")
    for session in SESSIONS:
        deliver(island.folder, session)
    island.wait("sessions listed", sessions=len(SESSIONS))
    island.passed("sessions listed")
    for page in PAGES:
        island.step(page + " page", "page", {"page": page}, page=page, moving=False)
    question = Question(island.folder)
    try:
        island.wait("question offered", questionPhase="available")
        island.step("question", "question", answering=True)
        island.send("answer", option=1)
        question.receive()
        island.wait("answer", questionPhase="helperAcknowledged")
        island.passed("answer")
        island.wait("return to sessions", answering=False, page="sessions")
        print("PASS return to sessions", flush=True)
    finally:
        question.close()
    island.step("close", "close", expanded=False)
    starts = island.state()["starts"]
    assert starts["eventReceiver"] == 1, "the test socket did not start"
    assert not any(count for kind, count in starts.items() if kind != "eventReceiver"), f"agent services ran: {starts}"
    print("PASS no agent service started", flush=True)
    island.send("quit")
    assert island.process.wait(timeout=15) == 0, "Quit failed"
    print("PASS quit", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--app", type=Path, help="use this debug build of Bunlet.app instead of building one")
    parser.add_argument("--artifacts", type=Path, help="folder for screenshots, outside the repository")
    parser.add_argument("--skip-capture", action="store_true", help="check the state without screenshots")
    options = parser.parse_args()
    artifacts = None
    if not options.skip_capture:
        artifacts = (options.artifacts or Path(tempfile.mkdtemp(prefix="bunlet-screenshots-", dir=TEMPORARY))).resolve()
        if artifacts.is_relative_to(ROOT):
            parser.error("--artifacts must be outside the repository")
        artifacts.mkdir(parents=True, exist_ok=True)
    binary = isolated_app.executable((options.app or build()).resolve())
    # Stopping the script must still quit its copy of Bunlet and remove the temporary files.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit("Stopped."))
    before = isolated_app.personal_setup()
    failure = None
    with isolated_app.isolated_folder() as folder, isolated_app.preferences() as suite:
        process = subprocess.Popen([str(binary)], env=isolated_app.environment(folder, suite))
        try:
            exercise(Island(process, folder, artifacts))
        except (AssertionError, OSError, ValueError, subprocess.SubprocessError) as error:
            failure = str(error) or type(error).__name__
        finally:
            isolated_app.stop(process)
    if isolated_app.personal_setup() != before:
        failure = "; ".join(filter(None, [failure, "your hook launchers or agent settings changed during the run"]))
    else:
        print("PASS hook launchers and agent settings unchanged")
    if artifacts:
        print("Screenshots:", artifacts)
    if failure:
        raise SystemExit("FAIL " + failure)


if __name__ == "__main__":
    main()
