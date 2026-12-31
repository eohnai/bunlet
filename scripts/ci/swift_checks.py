"""The strict Swift commands, shared by CI and scripts/check.py so both fail on the same code."""

from pathlib import Path

WARNINGS_AS_ERRORS = ('-Xswiftc', '-warnings-as-errors')
# scripts/run.sh turns this into the same compiler flag. Everyday builds leave it unset.
STRICT_BUILD = {'BUNLET_WARNINGS_AS_ERRORS': '1'}
BUILD = ['bash', 'scripts/run.sh', '--build-only']


def test_command(scratch: Path) -> list[str]:
    return ['swift', 'test', '--no-parallel', '--scratch-path', str(scratch), *WARNINGS_AS_ERRORS]
