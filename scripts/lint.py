#!/usr/bin/env python3
"""Check Swift code against .swiftlint.yml with one pinned SwiftLint version.

The first run downloads SwiftLint, checks its SHA-256 and keeps it in a cache folder outside the repository.
"""

import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parent / 'ci'))
sys.dont_write_bytecode = True
import swift_checks

ROOT = Path(__file__).resolve().parents[1]
VERSION = '0.65.1'
# The SHA-256 of that version's portable_swiftlint.zip. Change both together.
SHA256 = 'c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0'


def swiftlint() -> Path:
    cache = Path(os.environ.get('RUNNER_TEMP') or Path.home() / 'Library/Caches') / 'bunlet-swiftlint'
    installed = cache / SHA256[:16] / 'swiftlint'
    if installed.is_file():
        return installed
    url = f'https://github.com/realm/SwiftLint/releases/download/{VERSION}/portable_swiftlint.zip'
    print(f'Downloading SwiftLint {VERSION}', file=sys.stderr)
    with urllib.request.urlopen(url, timeout=60) as response:
        content = response.read()
    if hashlib.sha256(content).hexdigest() != SHA256:
        raise SystemExit('The SwiftLint download does not match its pinned SHA-256.')
    installed.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=installed.parent) as folder:
        saved = Path(folder) / 'archive.zip'
        saved.write_bytes(content)
        with zipfile.ZipFile(saved) as opened:
            extracted = Path(opened.extract('swiftlint', folder))
        extracted.chmod(0o755)
        # A rename means an interrupted run cannot leave half a program.
        extracted.replace(installed)
    return installed


def run(folder: Path, *options: str) -> subprocess.CompletedProcess:
    # Xcode's SourceKit tells code from comments and strings.
    result = subprocess.run([str(swiftlint()), 'lint', '--strict', '--quiet', '--no-cache', *options], cwd=folder,
                            env=swift_checks.toolchain(), capture_output=True, text=True)
    # SwiftLint only warns when it cannot run a rule, which would let the mistake through.
    if 'Skipping enabled rule' in result.stderr or 'warning: ' in result.stderr:
        raise SystemExit('SwiftLint did not apply every rule:\n' + result.stderr)
    return result


def main() -> None:
    argparse.ArgumentParser(description=__doc__).parse_args()
    reporter = 'github-actions-logging' if os.environ.get('GITHUB_ACTIONS') == 'true' else 'xcode'
    result = run(ROOT, '--reporter', reporter)
    print(result.stdout + result.stderr, end='')
    if result.returncode:
        raise SystemExit(1)
    print('Swift lint: no problems.')


if __name__ == '__main__':
    main()
