import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location("github_status", Path(__file__).resolve().parents[1] / "bunlet-github.py")
github = importlib.util.module_from_spec(spec)
spec.loader.exec_module(github)


class GitHubStatusTests(unittest.TestCase):
    def test_tracks_review_and_only_latest_workflow_for_the_head(self):
        pr = dict(state="OPEN", reviewDecision="CHANGES_REQUESTED", url="https://github.com/x/y/pull/7", headRefOid="a"*40)
        run = dict(status="completed", conclusion="failure", workflowName="Unit",
                   url="https://github.com/x/y/actions/runs/3", number=3, attempt=2, updatedAt="2026-12-15T10:00:00Z")
        first = dict(run, attempt=1, conclusion="success")
        older = dict(run, number=2, attempt=3, conclusion="success", updatedAt="2026-12-16T10:00:00Z")
        skipped = dict(run, conclusion="skipped", workflowName="Deploy")
        with patch.object(github, "query", side_effect=[pr, [older, first, run, skipped]]) as query:
            self.assertEqual(github.records("x/y", 7), [
                ("pullRequest", "#7", "changesRequested", pr["url"]),
                ("ci", "#7 · aaaaaaa · Unit", "failed", run["url"])])
            self.assertIn(pr["headRefOid"], query.call_args.args)

    def test_merge_overrides_old_review(self):
        pr = dict(state="MERGED", reviewDecision="APPROVED", url="https://github.com/x/y/pull/7", headRefOid="b"*40)
        with patch.object(github, "query", side_effect=[pr, []]):
            self.assertEqual(github.records("x/y", 7)[0][2], "merged")
