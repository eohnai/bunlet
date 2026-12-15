---
summary: Bunlet asks the installed Claude Code for the account's 5-hour and weekly limits while a Claude session is active.
---

# Claude allowance

## Behavior

`AgentUsageController` starts the user's `claude` command for a moment and sends it one `get_usage` request. Claude Code
signs itself in and answers with the limits its own `/usage` screen shows. They cover the whole account, so use in the
desktop app, in a browser and on other Macs counts. Bunlet keeps the 5-hour and weekly limits: percent used and reset
time.

Bunlet sends `{"subtype":"get_usage","skip_behaviors":true}` in a control request.
It skips `initialize` because that response includes the account email.
If `rate_limits_available` is false, Bunlet reports a signed-out account.

| When | Next read |
| --- | --- |
| Bunlet starts with Claude monitoring on | Once, with or without a session |
| A Claude session is active | Every 5 minutes, or 5 seconds after a limit resets, but at least 1 minute apart |
| A read times out or fails to start | After 1, 5, 10, 20, then every 30 minutes while a session is active |
| Claude Code is missing, signed out or too old | Every 30 minutes while a session is active |
| A session starts | At once, unless the last good reading is not due yet |
| **Check** in Settings | At once |

**Settings → Agents → Connection Settings → Claude Code → Usage Limits** shows the age of the reading, or the step that
fixes a problem: install Claude Code, sign in, or update it.

Only the command-line program is used, found in `PATH` and the usual install folders. The copy inside the Claude desktop
app is not ([0041](#decisions)).

## Requirements

- No prompt and no model request. Bunlet never reads credentials.
- The process runs without the user's settings, hooks, plugins, tools or MCP servers. It saves no session and does not
  update itself. Account and routing variables from an agent that started Bunlet are not passed on. `CLAUDE_CONFIG_DIR` is.
- A read lasts at most 20 seconds, with 1 MB of output and 256 KB per line. Claude Code then gets 3 seconds to exit by
  itself before Bunlet stops it. Cancelling stops only the process Bunlet started.
- Only one read runs at a time. Turning Claude monitoring off stops reads.
- Missing windows and reset times stay missing. A value over 100 reads as 100, and a negative or unreadable one rejects
  the reading.
- A timeout or a failed start keeps the last reading. Any other failure removes it.
- Quota has its own store and never adds data to session events.

## Out of scope

- Showing the badges: [allowance-strip](../notch/allowance-strip.md).
- Removing the status-line wrapper from earlier versions: [claude-setup](../sessions/claude-setup.md).
- Limits for a single model, and extra usage in money.

## Open work

- [ ] Check the Usage Limits result on older Claude Code versions.
- [ ] Compare both quota windows with Claude's own usage display on other plan types.
- [ ] Run Check with the CLI signed out in normal use and confirm Settings gives sign-in guidance.
- A proxy set only in Claude's own settings is not applied, so reads can fail on a network that needs it.

## Decisions

- **0041. Ask the installed Claude Code CLI for limits with one `get_usage` request.** Status-line forwarding misses
  desktop sessions. Claude Code handles its own authentication and answers without starting a model turn. (2026-12-03)

See [Codex allowance decisions](codex-allowance.md#decisions) for the original choice of provider interfaces and the
[quota rules](../notch/allowance-strip.md#quota-readings) for current rules.
