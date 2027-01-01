"""The strict Swift commands, shared by CI and scripts/check.py so both fail on the same code."""

import os
from pathlib import Path
import subprocess

WARNINGS_AS_ERRORS = ('-Xswiftc', '-warnings-as-errors')
# scripts/run.sh turns this into the same compiler flag. Everyday builds leave it unset.
STRICT_BUILD = {'BUNLET_WARNINGS_AS_ERRORS': '1'}
XCODE = Path('/Applications/Xcode.app/Contents/Developer')
BUILD = ['bash', 'scripts/run.sh', '--build-only']


def test_command(scratch: Path) -> list[str]:
    return ['swift', 'test', '--no-parallel', '--scratch-path', str(scratch), *WARNINGS_AS_ERRORS]


def toolchain() -> dict[str, str]:
    """The Command Line Tools have no Swift Testing or matching SourceKit, so use Xcode unless a toolchain is already chosen."""
    environment = dict(os.environ)
    if 'DEVELOPER_DIR' not in environment:
        chosen = subprocess.run(['xcode-select', '-p'], capture_output=True, text=True).stdout
        if 'CommandLineTools' in chosen and XCODE.is_dir():
            environment['DEVELOPER_DIR'] = str(XCODE)
    return environment
