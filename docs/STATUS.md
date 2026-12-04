# Status

## Now

Since `v0.1.8`, the open island fits two full quota badges beside the notch on the development
MacBook Air ([session island](specs/notch/session-island.md#decisions)).

The open island groups sessions by project. Its list button switches to a flat list and remembers the choice.
Collapsed projects still count toward the closed pill, while shortcuts target the rows on display. A new approval or
question expands its project.

The closed island is 56 points wider than the notch, like the reference island 0.1.50: 241 points on a MacBook Pro with a
185-point notch. **Notch width** adjusts it, and saved values are kept.

Bunlet checks delayed resumes against the end event. Quota hover names the first failure, and switch-session
registration follows the visible row count while the island is open. Permission shortcuts, selection and hiding follow
the listed rows, so a removed row's request is never answered by a shortcut. Each trimmed answer blocks Submit on its
own, and a typed reply cannot be cancelled midway.

Settings → Statistics can count Claude Code and Codex tokens from their local session files, behind a switch that is off
by default ([0040](decisions/0040-count-tokens-from-local-transcripts.md)). On 2026-12-03 its totals matched a separate
count of the development Mac's files. It has not been used in the running app.

Claude's limits come from the installed `claude` command instead of its status line, so they also cover the desktop app
([0041](decisions/0041-read-claude-limits-through-claude-code.md)). **Connection Settings** says when Claude Code needs to
be installed, signed in or updated, and offers to remove the old status-line wrapper.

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

Hook setup records keep matching after a restart renumbers the disk
([0042](decisions/0042-match-setup-records-without-the-device-number.md)). Before this, every Remove and Connect on the
development Mac reported a conflict.

Hooks run launchers in `~/Library/Application Support/NotchPet/Launchers/`, which each launch points at that copy's
helpers ([0043](decisions/0043-run-hooks-through-fixed-launchers.md)). Updates, moved copies and switching between the
development build and the installed app no longer change hook entries. Entries that named a helper inside the app move
to the launcher at the next launch. This has passed tests but has not run against real agents.

Check for Updates fails in 0.2.0 because the repository is private, so the feed URL returns 404 to Sparkle.

Hover-open and leave-to-close run through a small state machine, `IslandHoverTiming`
([0044](decisions/0044-pilot-island-hover-timing.md)). The user checked hovering and keyboard focus in the running app.

`python3 scripts/check-swift-size.py` checks Swift file and folder sizes locally and in CI
([0045](decisions/0045-check-swift-file-and-folder-sizes.md)). It has not run in hosted CI.

## Next

1. Check on the development Mac: start the development build, confirm Claude Code and Codex hooks move to the
   launchers, accept Codex's trust review once, and see events from both agents. After the next release, start it and
   confirm the hook files do not change. Until then, the installed 0.2.0 reports these entries as a conflict and leaves
   them alone.
2. Check on screen that clicks just outside the open island's edges reach the app underneath.
3. Check on screen: turn on **Count tokens from local sessions**, see the island's count rise after a reply, and turn it
   off again.
4. Check on screen: interrupt a turn with an open approval and send a new prompt (the row turns blue), leave
   Claude quiet for over 5 minutes (the badge keeps its color), click outside the island with hover-to-open off (it
   closes), and restart Bunlet with a quiet Codex session open (the Codex badge shows).
5. Check on screen: the Claude badge next to the Codex one, **Check** under **Usage Limits**, and removing the old
   status line.
6. Check on screen: the token chip, short badge labels, the switch-session shortcut as rows come and go, and desktop
   alerts and return navigation.
7. Review the hover timing pilot before extending it to notification auto-close, reveal or idle hiding.
8. For agent setup, test cancelling a write, retrying while it is still busy, and waiting for the worker to finish.
   Start with [ProviderSetupController](../Sources/BunletApp/Settings/Connections/ProviderSetupController.swift).
9. Split the files in the [size exception list](../scripts/swift-size-exceptions.json) by responsibility.

## Known problems

- After 128 sessions in one run, new sessions are refused even if the earlier ones have ended. Restarting Bunlet or
  turning monitoring off clears them. The [event contract](contracts/agent-events-v1.md) sets this limit, so changing it
  needs a decision.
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
