"""Select native checks from the checked-out tree. Uncertain inputs require full CI."""

import json
import os
from pathlib import Path
import re
import subprocess


def git(*args):
    return subprocess.check_output(['git', *args])


def api(path):
    result = subprocess.run(
        ['gh', 'api', f"repos/{os.environ['GITHUB_REPOSITORY']}/{path}"],
        capture_output=True, check=True, timeout=12,
    )
    return json.loads(result.stdout)


def docs_only(base):
    if not re.fullmatch('[0-9a-f]{40}', base):
        return False
    # Include both sides of renames. Some JSON files under docs/ are Swift test inputs.
    names = git('diff', '--name-only', '--no-renames', '-z', base, 'HEAD', '--').split(b'\0')[:-1]
    return bool(names) and all(
        path.endswith(b'.md') and (path.startswith(b'docs/') or b'/' not in path)
        for path in names
    )


def successful_run(event, sha):
    if not re.fullmatch('[0-9a-f]{40}', sha):
        return None
    runs = api(f'actions/workflows/ci.yml/runs?event={event}&head_sha={sha}&per_page=1')['workflow_runs']
    if runs and runs[0]['head_sha'] == sha and runs[0]['conclusion'] == 'success':
        return runs[0]
    return None


def tested_merge(sha, tree):
    for pr in api(f'commits/{sha}/pulls'):
        if not (pr['merged_at'] and pr['base']['ref'] == 'main' and pr['merge_commit_sha'] == sha):
            continue
        run = successful_run('pull_request', pr['head']['sha'])
        if not run:
            continue
        # PR runs are indexed by head SHA, but checkout tests GitHub's synthetic merge.
        # Only a full run uploads this archive. Never download or execute PR artifacts.
        expected = f"notch-pet-{tree}-{run['id']}-{run['run_attempt']}"
        artifacts = api(f"actions/runs/{run['id']}/artifacts")['artifacts']
        if any(item['name'] == expected and item['expired'] is False for item in artifacts):
            print(f"Matched PR #{pr['number']} CI run {run['id']} for tree {tree}")
            return True
    return False


def scope(event, payload, sha, tree):
    if event == 'pull_request':
        return 'docs' if docs_only(payload['pull_request']['base']['sha']) else 'full'
    if event == 'push':
        before = payload['before']
        if docs_only(before):
            # A docs push can cancel a code push before its native jobs finish.
            return 'docs' if successful_run('push', before) else 'full'
        if tested_merge(sha, tree):
            return 'verified'
    return 'full'


def main():
    tree = git('rev-parse', 'HEAD^{tree}').decode().strip()
    try:
        payload = json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_bytes())
        selected = scope(os.environ['GITHUB_EVENT_NAME'], payload, os.environ['GITHUB_SHA'], tree)
    except (OSError, subprocess.SubprocessError, ValueError, TypeError, KeyError, IndexError):
        print('Could not confirm a reduced check scope. Running full CI.')
        selected = 'full'
    print(f'CI scope: {selected}')
    with open(os.environ['GITHUB_OUTPUT'], 'a') as output:
        output.write(f'scope={selected}\ntree={tree}\n')


if __name__ == '__main__':
    main()
