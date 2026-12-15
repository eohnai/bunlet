---
summary: Each session row shows its agent, folder, prompt timer and previews. A request with no reply channel gets its own card.
---

# Session rows

## How it works

A row has a 32-point phase icon, the agent badge in its color (Codex, Claude Code, Cursor, Antigravity or OpenCode), a short session ID when two sessions share a folder, and a timer.
The project heading supplies the folder name in project groups. Flat lists, agent groups and the monitor show it in the row. Each agent has a bundled logo beside its name.
The floating monitor uses the same badge. Open the ellipsis to see **Runs in**
when Bunlet can identify the terminal or app. For tmux this shows tmux because the outer app can be stale.
The prompt appears below the headline. A completed turn adds its reply preview ([0019](#decisions)). Paths inside the session
folder are shown relative to it. A failed Claude or Antigravity turn shows **Failed** ([antigravity-setup](../sessions/antigravity-setup.md#decisions)).

The phase icon is Bunlet's lionhead rabbit mark (`BunletMark`): calm sky blue with a soft breath while working,
perked warm amber with an alert pip while waiting for an approval or answer, calm emerald when the response is ready,
and coral red with a drooped ear and alert pip when the turn failed ([0035](../sessions/session-state.md#decisions)).
Status words appear only for failed (red) and ended. Every state is still in the row's accessibility label.

Rows show a warm hover surface and an unmistakable selection surface with border when active or focused by keyboard.
Clicking a row jumps to the session's terminal or app ([pane navigation](../sessions/pane-navigation.md)) and collapses
the island. On hover or selection, buttons at the right toggle full path, session ID and update time (`ellipsis`) or remove the
row from the list (`trash`).

A request with no local reply channel shows an amber-accented card with the tool name, "Approval" or "Question",
terminal guidance and **Return to session**. A request with a verified channel shows its [action card](../README.md#actions):
approval cards summarize common tool inputs (command, file path, URL, search pattern) with raw JSON behind a
"Show raw input" disclosure, visually separate **Allow once**, **Always allow**, and **Deny** with configured shortcut
keycaps, and show concise plain-English status copy only when needed. Follow-up and terminal-reply triggers use native
SF Symbols rather than emoji.

**Workspace and activity.** Opening a row in a visible list, starting a turn or toggling details refreshes the
local branch. Linked checkouts show **Worktree**. Detached HEAD shows a short commit ID. If Git metadata is
missing or unavailable, no branch appears. Claude context remaining appears only for an explicit whole percentage.
Ordinary lifecycle hooks may omit it. The ellipsis opens the path, session ID, pin control and up to eight
recent changes with times, tools and running child counts. Right-click for pin and [alert controls](attention.md).

## Requirements

- The timer starts at the turn's `UserPromptSubmit` and stops at its final duration on `Stop`. It is computed from
  millisecond timestamps and hidden for idle, ended and turnless sessions.
- The timer ticks once a second only while the panel is open and a timer is running, using a conditional `TimelineView`.
- Rows show only the tool name from a request, never command or tool input.

## Delivered

- [x] Show agent, timer and available preview on the row and project on the row or group.

## Open work

- [ ] Open two sessions in one folder and check the short IDs distinguish them.
- [ ] Finish one turn while another runs and check only the active timer keeps advancing.
- [ ] Open a waiting request and check the card offers the actions available through its channel.
- [ ] Trigger a failed Claude turn and check the row shows a red hare and Failed.

## Decisions

- **Show the project once per group.** Keep the agent mark and name together without a tinted background.
  Plain timers and muted IDs leave more space for identity. Reserve button space so hover never moves the text.
  Keep the branch in secondary text and retain the full path in details.

- **Share agent marks across surfaces.** Use the Cursor 2.5D cube, full-color Antigravity mark and transparent
  OpenCode variants alongside the existing Codex and Claude Code logos. The island and monitor use dark backgrounds.
  Settings switches OpenCode artwork with its appearance. Enlarge Antigravity inside the same frame to compensate
  for the artwork's margins. Keep the name when an asset cannot load. See [sources](../../../Sources/BunletApp/Resources/Logos/SOURCES.md).

- Keep tool changes in the ellipsis history. Adding and removing a live tool line resizes the panel during a turn.

- **Keep the host in details for every agent.** The badge identifies the agent once. Moving the host away from the
  timer leaves room for the folder and avoids repeating editor names in the island and pet monitor.

- **Read Git metadata only while the row is active.** Walk up to 32 directories and read at most 1 KiB per
  current-user Git marker, HEAD or commondir file. Do not run Git, read remotes or watch the filesystem.
  This keeps work off the timer path. See [session history](../sessions/session-state.md#decisions).

- **0019. Show short previews of the latest prompt and reply from hooks.** The user wanted rows that read like the
  reference. Bounded previews extend metadata-only events without storing conversation logs.
  [0040](../telemetry/statistics.md#decisions) permits transcript reads solely for token counts. (2026-11-12)
- **D3. Let read-only views observe stores and use pure formatting. Add presentation models for owned workflow state.**
  One model per view repeats state and risks stale copies. Use a model for async actions, drafts or validation.
  `ObservableObject` was [replaced 2026-10-31](desktop-recovery.md#decisions). (2026-10-30)
- **0025. Show Claude subagents as a parent-row count.** The reference comparison exposed missing activity. Separate
  rows would split that activity from the session it belongs to. ^[inferred] (2026-11-16)

See the [island UI decision](session-island.md#decisions) for the reference layout.
