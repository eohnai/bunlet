---
summary: Bunlet reads Gemini and Claude/GPT quota windows from the signed-in Antigravity CLI.
---

# Antigravity allowance

With Antigravity monitoring enabled, Bunlet looks for the `agy` command on the search path and in the usual
installation folders. This requires an existing Google sign-in. The Antigravity desktop app alone and Gemini
API keys do not provide this reading.

Bunlet checks once on startup and refreshes while a session is active, using the same five-minute schedule,
reset timing and retry delays as [Claude](claude-allowance.md#behavior). Disabling the provider cancels the
read. The version check has a three-second deadline and the usage command has fifteen seconds. Each accepts
up to 1 MB of output and requires a clean exit.

## Open work

- [ ] Compare both quota pools with a signed-in CLI before and after a reset. Check the missing CLI state separately.

## Decisions

- Check `agy --version` before running [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage/).
  The command requires a stable version of at least 1.5.22. Skipping older or unrecognized versions keeps
  an unknown command from becoming a prompt. Bunlet does not start the GUI, initiate login or open credential files.
- Keep the Gemini and Claude/GPT pools separate because usage in one pool does not consume the other.
  Accept only known five-hour and weekly percentages from a successful usage response. Counts lack a denominator.
  An epoch reset means the window has yet to start. Skip unknown pools and discard the raw response.
- Missing and unsupported readings have no percentage. A timeout or unavailable CLI process can leave the last
  successful reading visible until reset. A malformed reply or a missing installation clears it.
