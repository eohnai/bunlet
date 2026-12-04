"""Exercise the local/CI command against disposable Git indexes."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


CHECK = Path(__file__).resolve().parents[1] / "check-swift-size.py"


class SwiftSizeTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.git("init", "--quiet")
        self.exceptions = self.root / "scripts/swift-size-exceptions.json"
        self.exceptions.parent.mkdir()
        self.exceptions.write_text("{}")

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.root, check=True, capture_output=True)

    def source(self, name, lines, tracked=True):
        path = self.root / name
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_bytes(b"// line\n" * lines)
        if tracked:
            self.git("add", "--", name)
        return path

    def check(self, status, *messages, actions=False):
        result = subprocess.run(
            [sys.executable, str(CHECK)], cwd=self.root, capture_output=True, text=True,
            env={**os.environ, "GITHUB_ACTIONS": "true" if actions else "false"},
        )
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        for message in messages:
            self.assertIn(message, result.stdout)
        return result.stdout

    def test_line_boundaries(self):
        for lines, status, warnings in [(250, 0, 0), (251, 0, 1), (300, 0, 1), (301, 1, 0)]:
            with self.subTest(lines=lines):
                self.source("Tests/File.swift", lines)
                self.check(status, f"Swift files checked: 1. Warnings: {warnings}. Errors: {status}.")

    def test_working_tree_counts_blank_comments_crlf_and_unterminated_last_line(self):
        path = self.source("Sources/One File.swift", 0)
        path.write_bytes(b"\r\n" * 125 + b"// comment\r\n" * 125 + b"let value = 1")
        self.check(0, "Sources/One File.swift: warning: 251 lines")

    def test_direct_folder_counts_and_scope(self):
        for index in range(10):
            self.source(f"Sources/Island/File{index}.swift", 0)
        self.source("Sources/Island/Child/Nested.swift", 1)
        self.source("Sources/Island/Untracked.swift", 301, tracked=False)
        self.source("Sources/Island/README.md", 301)
        self.source("Tools/Outside.swift", 301)
        self.check(0, "Swift files checked: 11. Warnings: 0. Errors: 0.")
        self.source("Sources/Island/Eleventh.swift", 1)
        self.check(0, "Sources/Island: warning: 11 direct Swift files", "Warnings: 1. Errors: 0.")

    def test_exception_freezes_then_ratchets_and_retires(self):
        name = "Sources/Legacy.swift"
        self.exceptions.write_text(json.dumps({name: 325}))
        self.source(name, 325)
        self.check(0, "temporary ceiling 325")
        self.source(name, 326)
        self.check(1, "326 lines exceed the 325-line ceiling")
        self.source(name, 312)
        self.check(1, "lower the ceiling to 312")
        self.exceptions.write_text(json.dumps({name: 312}))
        self.check(0, "temporary ceiling 312")
        self.source(name, 300)
        self.check(1, "remove the exception")
        self.exceptions.write_text("{}")
        self.check(0, "300 lines")

    def test_rename_requires_moving_the_exception(self):
        old, new = "Sources/Legacy.swift", "Sources/Island/Legacy.swift"
        self.exceptions.write_text(json.dumps({old: 325}))
        self.source(old, 325)
        (self.root / new).parent.mkdir()
        self.git("mv", old, new)
        self.check(1, "exception has no tracked Swift file", "325 lines exceed the 300-line ceiling")
        self.exceptions.write_text(json.dumps({new: 325}))
        self.check(0, "temporary ceiling 325")

    def test_reports_action_annotations_and_keeps_scanning_after_an_error(self):
        self.source("Sources/A,File.swift", 301)
        self.source("Tests/B.swift", 251)
        self.check(1, "::error file=Sources/A%2CFile.swift::301 lines",
                   "::warning file=Tests/B.swift::251 lines", actions=True)


if __name__ == "__main__":
    unittest.main()
