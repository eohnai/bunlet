# Status

## Now

Since `v0.1.8`, the open island fits two full quota badges beside the notch on the development
MacBook Air ([session island](specs/notch/session-island.md#decisions)).

The open island groups sessions by project. Its list button switches to a flat list and remembers the choice.
Collapsed projects still count toward the closed pill, while shortcuts target the rows on display. A new approval or
question expands its project.

The closed island is 56 points wider than the notch, like the reference island 0.1.50: 241 points on a MacBook Pro with a
185-point notch. **Notch width** adjusts it, and saved values are kept.

Bunlet checks delayed resumes against the end event, keeps token baselines through Reset, and counts
accepted Claude token readings without quota windows. Quota hover names the first failure, and switch-session
registration follows the visible row count while the island is open. Permission shortcuts, selection and hiding follow
the listed rows, so a removed row's request is never answered by a shortcut. Claude token totals reach Statistics through
the usage socket. Each trimmed answer blocks Submit on its own, and a typed reply cannot be cancelled midway.

The user reports that session tracking works for Codex in ChatGPT, Claude Code in Claude Desktop, and sessions
started in the Cursor Agents window. A Cursor row shows the project name, submitted prompt preview and elapsed timer.

Pull request #49 (`feat/settings-revamp`) builds [0037](decisions/0037-revamp-settings-to-match-reference-0-1-49.md):
Settings in the reference island 0.1.49's look and page layout, Hover or Click opening with a hover delay, hover reveal
for hidden islands, auto-hide at idle, panel and notch width, and a Quit row. None of it has been checked on screen.

Settings opens wider and stacks long controls on narrow windows. Agents shows status and a monitoring switch per agent.
**Connection Settings** opens setup and evidence, and **Check** runs on request. Pets and Icons has a desktop-pet switch
and a visible **Custom Pet** section with the current artwork and one import button.

[0038](decisions/0038-reply-through-telegram-when-the-screen-is-locked.md), replying through Telegram while the screen
is locked, is proposed and not accepted.

## Next

1. Check on screen that clicks just outside the open island's edges reach the app underneath.
2. Build token counting from local transcripts, off by default
   ([0040](decisions/0040-count-tokens-from-local-transcripts.md)). The reader and daily totals exist. The app does not
   use them yet, so it opens no transcript.
3. Check on screen: interrupt a turn with an open approval and send a new prompt (the row turns blue), leave
   Claude quiet for over 5 minutes (the badge keeps its color), click outside the island with hover-to-open off (it
   closes), and restart Bunlet with a quiet Codex session open (the Codex badge shows).
4. Check on screen: the token chip, short badge labels, the switch-session shortcut as rows come and go, and desktop
   alerts and return navigation.

## Known problems

- After 128 sessions in one run, new sessions are refused even if the earlier ones have ended. Restarting Bunlet or
  turning monitoring off clears them. The [event contract](contracts/agent-events-v1.md) sets this limit, so changing it
  needs a decision.
- Claude token totals undercount ([statistics](specs/telemetry/statistics.md)). Codex has no token totals.
- A usage observation can expire another provider's last quota reading after 24 hours
  ([quota badge retention proposal](specs/notch/allowance-strip.md#open-work)).
- Two tests fail intermittently when the full suite runs in parallel on a busy machine
  ([CI](specs/automation/ci.md#open-work)).
- `swift test` and `bash scripts/run.sh` need the Xcode toolchain: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
  The Command Line Tools fail with `no such module 'Testing'`. Both toolchains share the `notch-pet-dev` build folder,
  so a Command Line Tools build after an Xcode build fails with `module compiled with Swift 6.3.2 cannot be imported
  by the Swift 6.2.3 compiler`.
- Tests leave `bunlet-agent-defaults-<UUID>` preference domains on the development Mac. They are not removed after the
  run.
- Stale: `specs/sessions/session-state.md:10` is a wrapped prose line that starts with `status:`, so the progress board
  reads it as the spec's status.
- Hook payloads for Claude `StopFailure` and subagents and Codex `PermissionRequest` replies still need real-run checks.
  Tracking a Cursor session launched from a terminal and receiving assistant reply text through
  `afterAgentResponse` remain unverified.
- Many features have not been checked on screen. Each spec's **Open work** lists what remains.
