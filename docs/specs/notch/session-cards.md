---
summary: Each session row shows its agent, folder, prompt timer and previews. A request with no reply channel gets its own card.
---

# Session rows

## How it works

A row has a 32-point phase icon, the agent badge in its color (Codex, Claude Code, Cursor, Antigravity or OpenCode), the project folder name,
a short session ID chip when two sessions share a folder, and a timer chip. Codex and Claude Code show their logo before
the badge. Cursor, Antigravity and OpenCode have no bundled logo, so their badges are text only. A chip before the timer names the terminal or app the
session runs in, such as Otty, tmux, ChatGPT or Antigravity. It is left out when the host is unknown or its app is not installed, and
when a long folder name needs the room in the narrow pet panel. Inside tmux the chip says tmux, because the outer
terminal's name can be out of date. Below the headline are "You: {prompt preview}", then
"Using {tool}" while working or the reply preview when done ([0019](#decisions)). Paths inside the session
folder are shown relative to it. A failed Claude turn shows **Failed**. Antigravity's failed turns end as response ready ([antigravity-setup](../sessions/antigravity-setup.md#decisions)).

The phase icon is Bunlet's lionhead rabbit mark (`BunletMark`): calm sky blue with a soft breath while working,
perked warm amber with an alert pip while waiting for an approval or answer, calm emerald when the response is ready,
and coral red with a drooped ear and alert pip when the turn failed ([0035](../sessions/session-state.md#decisions)).
Status words appear only for failed (red) and ended. Every state is still in the row's accessibility label.

Rows show a warm hover surface and an unmistakable selection surface with border when active or focused by keyboard.
Clicking a row jumps to the session's terminal or app ([pane navigation](../sessions/pane-navigation.md)) and collapses
the island. Rounded icon buttons at the right toggle full path, session ID and update time (`ellipsis`) or remove the
row from the list (`trash`).

A request with no local reply channel shows an amber-accented card with the tool name, "Approval" or "Question",
terminal guidance and **Return to session**. A request with a verified channel shows its [action card](../README.md#actions):
approval cards summarize common tool inputs (command, file path, URL, search pattern) with raw JSON behind a
"Show raw input" disclosure, visually separate **Allow once**, **Always allow**, and **Deny** with configured shortcut
keycaps, and show concise plain-English status copy only when needed. Follow-up and terminal-reply triggers use native
SF Symbols rather than emoji.

## Requirements

- The timer starts at the turn's `UserPromptSubmit` and stops at its final duration on `Stop`. It is computed from
  millisecond timestamps and hidden for idle, ended and turnless sessions.
- The timer ticks once a second only while the panel is open and a timer is running, using a conditional `TimelineView`.
- Rows show only the tool name from a request, never command or tool input.

## Delivered

- [x] Show the agent, project, prompt timer and available preview on each row.

## Open work

- [ ] Open two sessions in one folder and check the ID chips distinguish them.
- [ ] Finish one turn while another runs and check only the active timer keeps advancing.
- [ ] Open a waiting request and check the card offers the actions available through its channel.
- [ ] Trigger a failed Claude turn and check the row shows a red hare and Failed.

## Decisions

- **0019. Show short previews of the latest prompt and reply from hooks.** The user wanted rows that read like the
  reference. Bounded previews extend metadata-only events without storing conversation logs.
  [0040](../telemetry/statistics.md#decisions) permits transcript reads solely for token counts. (2026-11-12)
- **D3. Let read-only views observe stores and use pure formatting. Add presentation models for owned workflow state.**
  One model per view repeats state and risks stale copies. Use a model for async actions, drafts or validation.
  `ObservableObject` was [replaced 2026-10-31](desktop-recovery.md#decisions). (2026-10-30)
- **0025. Show Claude subagents as a parent-row count.** The reference comparison exposed missing activity. Separate
  rows would split that activity from the session it belongs to. ^[inferred] (2026-11-16)

See the [island UI decision](session-island.md#decisions) for the reference layout.
