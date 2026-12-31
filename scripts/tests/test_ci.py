"""Exercise CI decisions locally without contacting GitHub or running macOS jobs."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

CI = Path(__file__).resolve().parents[1] / 'ci'
sys.path.insert(0, str(CI))
sys.dont_write_bytecode = True
import check_scope
import swift_checks

BASE = 'a' * 40
HEAD = 'b' * 40
MERGE = 'c' * 40
TREE = 'd' * 40
PR = {'base': {'ref': 'main', 'sha': BASE}, 'head': {'sha': HEAD},
      'merge_commit_sha': MERGE, 'merged_at': '2026-12-17T00:00:00Z', 'number': 1}
RUN = {'id': 12, 'run_attempt': 2, 'conclusion': 'success', 'head_sha': HEAD}
ARTIFACT = {'name': f'notch-pet-{TREE}-12-2', 'expired': False}


class ScopeTests(unittest.TestCase):
    def test_draft_and_ready_pr_use_all_changes_including_renames(self):
        for paths, expected in [
            (b'README.md\0docs/specs/test.md\0', 'docs'),
            (b'docs/notes/examples.json\0', 'full'),
            (b'Package.swift\0docs/renamed.md\0', 'full'),
            (b'Sources/Resources/data.md\0', 'full'),
            (b'.github/workflows/ci.yml\0', 'full'),
            (b'', 'full'),
        ]:
            for draft in (True, False):
                payload = {'pull_request': {**PR, 'draft': draft}}
                with self.subTest(paths=paths, draft=draft), patch.object(check_scope, 'git', return_value=paths) as git:
                    self.assertEqual(check_scope.scope('pull_request', payload, MERGE, TREE), expected)
                    git.assert_called_once_with('diff', '--name-only', '--no-renames', '-z', BASE, 'HEAD', '--')

    def test_manual_is_full(self):
        self.assertEqual(check_scope.scope('workflow_dispatch', {}, MERGE, TREE), 'full')

    def test_docs_push_cannot_hide_cancelled_code_push(self):
        for result in ('success', 'failure', 'cancelled', None):
            with patch.object(check_scope, 'git', return_value=b'docs/STATUS.md\0'), \
                    patch.object(check_scope, 'api', return_value={'workflow_runs': [dict(RUN, head_sha=BASE, conclusion=result)]}) as api:
                expected = 'docs' if result == 'success' else 'full'
                self.assertEqual(check_scope.scope('push', {'before': BASE}, MERGE, TREE), expected)
                api.assert_called_once_with(f'actions/workflows/ci.yml/runs?event=push&head_sha={BASE}&per_page=1')

    def test_merge_requires_exact_successful_pr_tree_and_attempt(self):
        for prs, runs, artifacts, expected in [
            ([], [], [], 'full'),
            ([dict(PR, merge_commit_sha=HEAD)], [RUN], [ARTIFACT], 'full'),
            ([dict(PR, merged_at=None)], [RUN], [ARTIFACT], 'full'),
            ([PR], [], [], 'full'),
            ([PR], [dict(RUN, head_sha=BASE)], [ARTIFACT], 'full'),
            ([PR], [dict(RUN, conclusion='failure')], [ARTIFACT], 'full'),
            ([PR], [RUN], [], 'full'),
            ([PR], [RUN], [dict(ARTIFACT, expired=True)], 'full'),
            ([PR], [RUN], [dict(ARTIFACT, name=f'notch-pet-{HEAD}-12-2')], 'full'),
            ([PR], [dict(RUN, run_attempt=3)], [ARTIFACT], 'full'),
            ([PR], [RUN], [ARTIFACT], 'verified'),
        ]:
            responses = {
                f'commits/{MERGE}/pulls': prs,
                f'actions/workflows/ci.yml/runs?event=pull_request&head_sha={HEAD}&per_page=1': {'workflow_runs': runs},
                'actions/runs/12/artifacts': {'artifacts': artifacts},
            }
            with self.subTest(responses=responses), patch.object(check_scope, 'git', return_value=b'Package.swift\0'), \
                    patch.object(check_scope, 'api', side_effect=responses.__getitem__):
                self.assertEqual(check_scope.scope('push', {'before': BASE}, MERGE, TREE), expected)

    def test_missing_history_or_api_error_falls_back_to_full(self):
        with tempfile.TemporaryDirectory() as tmp:
            event, output = Path(tmp) / 'event', Path(tmp) / 'output'
            event.write_text(json.dumps({'before': BASE}))
            env = dict(GITHUB_EVENT_PATH=str(event), GITHUB_EVENT_NAME='push', GITHUB_OUTPUT=str(output), GITHUB_SHA=MERGE)
            with patch.dict(os.environ, env), patch.object(check_scope, 'api', side_effect=OSError), \
                    patch.object(check_scope, 'git', side_effect=[TREE.encode(), b'a.swift\0', TREE.encode(),
                                                                 subprocess.CalledProcessError(1, 'git')]):
                check_scope.main()
                check_scope.main()
            self.assertEqual(output.read_text(), f'scope=full\ntree={TREE}\n' * 2)


class RequiredTests(unittest.TestCase):
    def check(self, expected, scope='full', event='pull_request', states=None, receipts=None):
        jobs = {'workflow': 'success', 'contract': 'success', 'build': 'success', 'tests': 'success'}
        evidence = {job: 'true' for job in jobs}
        if scope != 'full':
            jobs.update(tests='skipped', build='skipped')
            evidence.update(tests='', build='')
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / 'notch-pet-ci/reports').mkdir(parents=True)
            env = dict(os.environ, RUNNER_TEMP=tmp, GITHUB_STEP_SUMMARY=str(Path(tmp) / 'summary'),
                       CI_SCOPE=scope, GITHUB_EVENT_NAME=event, CI_JOB_RESULTS=json.dumps({**jobs, **(states or {})}),
                       CI_EVIDENCE_RESULTS=json.dumps({**evidence, **(receipts or {})}))
            result = subprocess.run([sys.executable, str(CI / 'required-result.py'), '--reports'],
                                    env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
            self.assertEqual((Path(tmp) / 'notch-pet-ci/reports/required-exit-code.txt').read_text().strip(), str(expected))

    def test_only_planned_skips_pass(self):
        self.check(0)
        self.check(0, 'docs')
        self.check(0, 'verified', 'push')
        self.check(1, 'verified', 'pull_request')
        self.check(1, 'docs', 'workflow_dispatch')
        self.check(1, '')
        self.check(1, 'invalid')
        self.check(1, states={'tests': 'skipped'})
        self.check(1, 'docs', states={'contract': 'skipped'})
        self.check(1, 'docs', states={'build': 'cancelled'})
        self.check(1, states={'build': 'failure'})
        self.check(1, receipts={'build': ''})
        self.check(1, 'docs', receipts={'workflow': 'false'})



class StrictSwiftTests(unittest.TestCase):
    def test_ci_tests_and_build_fail_on_warnings(self):
        for job in ['tests', 'build']:
            with self.subTest(job=job), tempfile.TemporaryDirectory() as tmp:
                # Stand-ins record how the real check starts Swift, without compiling anything.
                record = Path(tmp) / 'record'
                swift = Path(tmp) / 'swift'
                swift.write_text(f'#!/bin/bash\nprintf "%s\\n" "$*" >> "{record}"\nexit 1\n')
                swift.chmod(0o755)
                env = dict(os.environ, RUNNER_TEMP=tmp, GITHUB_JOB=job, PYTHONDONTWRITEBYTECODE='1',
                           PATH=f"{tmp}:{os.environ['PATH']}")
                result = subprocess.run([sys.executable, str(CI / 'run-check.py')], env=env,
                                        cwd=CI.parents[1], capture_output=True, text=True)
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertIn(' '.join(swift_checks.WARNINGS_AS_ERRORS), record.read_text())


if __name__ == '__main__':
    unittest.main()
