# Usage

Owns reading account allowance windows for supported agents without storing credentials. Code: `Sources/Usage`.

## Specs
- `codex-allowance`: read Codex 5-hour and weekly limits from the read-only App Server while a session is active.
- `claude-allowance`: read Claude 5-hour and weekly limits through the installed `claude` CLI `get_usage` command.
- [Antigravity allowance](antigravity-allowance.md) covers Google sign-in and per-model-group limits through the installed `agy` CLI.

## Shared context
- Intake and retention contract: [usage-intake](../../contracts/usage-intake.md).
