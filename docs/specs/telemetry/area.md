# Telemetry

Owns opt-in, strictly local token counting and usage statistics stored outside the repository. Code: `Sources/Usage`, `Sources/BunletApp/Agents`.

## Specs
- `statistics`: opt-in daily Claude Code and Codex token totals counted locally from session files.
- `skill-history`: accepted direction for optional local skill-run telemetry.
