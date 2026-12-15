import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "bunlet-status.py"


class DeveloperStatusTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.target = self.home / "Library/Application Support/NotchPet/developer-status.json"

    def run_helper(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), *args], cwd=self.home,
                              env=dict(os.environ, HOME=str(self.home)), capture_output=True, text=True)

    def test_wrapped_command_passes_arguments_verbatim_and_preserves_exit_status(self):
        value = "$(touch unintended)"
        result = self.run_helper("tests", "--name", "Unit tests", "--", sys.executable, "-c",
                                 "import sys; print(sys.argv[1]); sys.exit(29)", value)
        self.assertEqual(result.returncode, 29)
        self.assertEqual(result.stdout.strip(), value)
        self.assertFalse((self.home / "unintended").exists())
        self.assertNotIn(value, self.target.read_text())
        self.assertEqual(json.loads(self.target.read_text())[0]["status"], "failed")
        self.assertEqual(self.run_helper("tests", "--name", "Unit tests", "--", "/usr/bin/true").returncode, 0)
        records = json.loads(self.target.read_text())
        self.assertEqual([r["status"] for r in records], ["passed"])

    def test_only_failed_checks_with_explicit_opt_in_request_a_notification(self):
        spec = importlib.util.spec_from_file_location("status_helper", SCRIPT)
        helper = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(helper)
        with patch.object(helper, "notify_failure") as notify, patch.object(helper, "publish", return_value=True):
            for status, flags in [("failed", []), ("passed", ["--notify-failure"]), ("failed", ["--notify-failure"])]:
                with patch.object(sys, "argv", ["helper", "build", "--name", "Debug", "--status", status, *flags]):
                    self.assertEqual(helper.main(), 0)
            notify.assert_called_once_with()

    def test_status_merge_preserves_other_projects_and_rejects_unrelated_links(self):
        self.assertEqual(self.run_helper("ci", "--name", "CI", "--status", "running").returncode, 0)
        self.assertEqual(self.run_helper("pullRequest", "--name", "#4", "--project", "/fictional",
                                         "--status", "approved", "--url", "https://github.com/x/y/pull/4").returncode, 0)
        self.assertEqual(len(json.loads(self.target.read_text())), 2)
        original = self.target.read_bytes()
        self.assertNotEqual(self.run_helper("ci", "--name", "CI", "--status", "passed",
                                            "--url", "file:///tmp/untrusted").returncode, 0)
        self.assertEqual(self.target.read_bytes(), original)

    def test_unreadable_snapshot_does_not_mask_a_build_failure_or_get_overwritten(self):
        self.target.parent.mkdir(parents=True)
        self.target.write_text("incomplete")
        result = self.run_helper("build", "--name", "Debug", "--", sys.executable, "-c", "raise SystemExit(17)")
        self.assertEqual(result.returncode, 17)
        self.assertEqual(self.target.read_text(), "incomplete")


if __name__ == "__main__":
    unittest.main()
