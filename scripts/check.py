#!/usr/bin/env python3
"""Run CI's code checks on this Mac before a pull request.

CI also checks its workflow files, the packaged archive and the hook helper.
"""

import argparse
import hashlib
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts/ci'))
sys.dont_write_bytecode = True
import swift_checks

QUICK = {
    'Swift sizes': ['scripts/check-swift-size.py'],
    'event contract': ['scripts/check-event-contract.py'],
    'CI rules': ['scripts/tests/test_ci.py'],
    'size rules': ['scripts/tests/test_swift_size.py'],
    'Swift lint': ['scripts/lint.py'],
    'lint rules': ['scripts/tests/test_lint.py'],
}


def report(name: str, passed: bool) -> bool:
    print('PASS' if passed else 'FAIL', name, flush=True)
    return passed


def quick_checks() -> bool:
    running = {name: subprocess.Popen([sys.executable, *command], cwd=ROOT, stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True) for name, command in QUICK.items()}
    passed = True
    for name, process in running.items():
        output = process.communicate()[0]
        if not report(name, process.returncode == 0):
            print(output)
            passed = False
    return passed


def swift_checks_pass() -> bool:
    environment = swift_checks.toolchain()
    version = subprocess.run(['swift', '--version'], env=environment, capture_output=True, check=True).stdout
    # One Swift version cannot read another's build files, and a strict build must not replace the usual one.
    folder = Path(environment.get('TMPDIR', '/private/tmp')) / ('bunlet-check-' + hashlib.sha256(version).hexdigest()[:8])
    # One at a time: a busy Mac can push timed tests past their deadlines.
    tests = subprocess.run(swift_checks.test_command(folder / 'tests'), cwd=ROOT, env=environment)
    tested = report('Swift tests, no warnings', tests.returncode == 0)
    build = subprocess.run(swift_checks.BUILD, cwd=ROOT, env={
        **environment, **swift_checks.STRICT_BUILD, 'BUNLET_BUILD_DIRECTORY': str(folder / 'app')})
    return report('app build, no warnings', build.returncode == 0) and tested


def main() -> None:
    argparse.ArgumentParser(description=__doc__).parse_args()
    # Quick failures come first, before the slow Swift build.
    if not (quick_checks() and swift_checks_pass()):
        raise SystemExit(1)
    print('All checks passed.')


if __name__ == '__main__':
    main()
