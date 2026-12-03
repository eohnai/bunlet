# 0041: Read Claude limits by asking Claude Code

- Status: accepted
- Date: 2026-12-03
- Amends: [0007](0007-read-supported-usage-data.md) (status-line forwarding for Claude) and
  [0040](0040-count-tokens-from-local-transcripts.md) ("The status line keeps supplying quota")
- Replaces: the quota forwarding part of [0024](0024-repair-hooks-and-connect-quota-at-launch.md), and
  [0031](0031-recover-a-replaced-claude-status-line.md) except for removing an existing wrapper

## Context

Bunlet got Claude's limits from a wrapper around the status line. On 2026-12-03 the user noticed that the Claude badge
was gone. The wrapper had stopped delivering for three reasons:

- The status line appears to run only in Claude's terminal app. The user had moved to the desktop app, and their last
  terminal use on record was 2026-11-25.
- The wrapper named `/Applications/Bunlet.app`, which no longer existed.
- The reference island had wrapped Bunlet's wrapper, which in turn ran the reference island's. Connecting again could
  have made the two call each other without end.

Claude Code answers a `get_usage` control request on its structured input with the same limits that `/usage` shows.
Vorssaint, another notch app, reads Claude's limits this way. Its code is GPL, so Bunlet follows the approach and copies
no code.

## Options

- **Keep the status line:** documented by Claude, but it misses desktop use and competes with other apps for one setting.
- **Ask Claude Code with `get_usage`:** covers the whole account and changes no configuration. The request was not found
  in Claude's public documentation, so an update can break it.
- **Read the desktop app's saved usage history:** needs no process, but it is another private format and exists only
  while the desktop app runs.
- **Call Claude's usage service directly:** needs the user's credentials, which 0007 rules out.

## Decision

Start the installed `claude` program for a moment and send it one `get_usage` request. The user approved this on
2026-12-03.

- **No turn and no credentials.** Bunlet sends no prompt and no model request. Claude Code signs itself in, and Bunlet
  never sees the sign-in.
- **Isolated.** The process runs without the user's settings, hooks, plugins, tools or MCP servers, saves no session and
  does not update itself. Hooks and settings that an organization manages still apply. A proxy kept only in Claude's own
  settings does not.
- **Only the command-line program.** The copy inside the Claude desktop app is not used. Vorssaint reports that it has no
  sign-in of its own, and Bunlet has not tested it.
- **When it reads.** Once when Bunlet starts, then every 5 minutes while a Claude session is active, and soon after a
  limit resets. Failures retry after 1, 5, 10, 20 and then every 30 minutes. A missing, signed-out or outdated Claude Code
  retries every 30 minutes, when a session starts, or when the user presses **Check**.
- **No misleading number.** A Claude limit leaves the badge when its reset time passes, and the weekly limit takes its
  place if it is still valid. The last reading is kept after a timeout or a failed start. It is dropped when Claude Code
  is missing, signed out, too old or answers in a form Bunlet cannot read.
- **The status line is retired.** Bunlet no longer installs, repairs or listens to a status-line wrapper. An existing one
  stays until the user removes it under **Old Status Line** or disconnects Claude. Until then its helper only runs the
  user's original command, and stops if it finds that it has been called by itself.

## Consequences

- Limits cover every device and app on the account that the command-line program is signed in to. If the desktop app uses
  another account, the badge shows the wrong one.
- People who only use the desktop app need to install the command-line program and sign in once.
- `NotchPetStatusLine` must keep shipping while older setups can still name it.
- An account without plan limits, such as an API key, gives the same answer as a signed-out one.

## Evidence

Checked on the user's Mac on 2026-12-03 with Claude Code 2.1.332:

- The request answered in 0.2 to 0.7 seconds and the process ended within 1.7 seconds. It left no session file and no new
  project entry.
- With an empty configuration folder it answered `rate_limits_available: false` instead of failing.

Not yet checked: older Claude Code versions, and other plan types.
