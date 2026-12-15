# Bunlet roadmap

Bunlet should answer three questions at a glance. Which session needs me? Where do I return to it?
Am I likely to run out of quota? Keep detail in the session’s **…** menu or Statistics so a busy island stays readable.

This is a proposed order for follow-up work. The [feature specs](specs/README.md) record accepted decisions.
The [reference notes](notes/reference-adoption.md) describe the Flux Island builds we inspected.

## Next up

### 1. Count Cursor and OpenCode tokens when the source is reliable

[Flux Island](notes/reference-adoption.md#how-the-reference-works) counts usage across four agents.
[Vorssaint](https://github.com/vorssaint/vorssaint-utils/releases) handles corrected Cursor counters and distinguishes
missing data from zero. Start with Cursor, then validate OpenCode separately.

- With local counting enabled, include dated, attributable usage in the existing daily totals and model breakdown.
  Reopening a transcript or correcting a counter must not count the same response twice.
- Label partial coverage. A day without measurements stays unknown. Show estimated cost only for priced usage.
- Check the source against [token counting and privacy rules](specs/telemetry/statistics.md) before expanding coverage.
  A local token count cannot establish the remaining subscription allowance.

### 2. Keep one task together across reviews and subagents

[Vorssaint](https://github.com/vorssaint/vorssaint-utils/releases) groups Codex edits, reviews and child work.
Extend [session identity](specs/sessions/session-state.md) only when the agent supplies a reliable parent link.

- Keep one parent row with a running child count. Open **…** to inspect child activity or jump to its source.
- A child waiting for input must remain reachable even if the parent finishes or its group is collapsed.
  A child finishing must never mark the parent done. Keep unrelated sessions in the same folder separate.

### 3. Make alert suppression specific to the active session

[Flux Island](notes/reference-adoption.md#how-the-reference-works) considers the frontmost app and, where available,
its active tab. Use [verified navigation targets](specs/sessions/pane-navigation.md) to distinguish two sessions
in one terminal. If pane A is visible and pane B needs approval, B should still alert. Test foreground, background
and unknown targets separately. Preserve the user’s mute, snooze and Focus choices.

## Explore after that

| Idea and reference | What it would add to Bunlet | Question to resolve first |
| --- | --- | --- |
| Quota details in Statistics · [CodexBar](https://github.com/steipete/CodexBar/blob/main/docs/ui.md) | Compare short and weekly windows, reset times, reading age and estimated time to exhaustion. Keep the island’s inline pace marker. | When is a reading too stale or a window too new to show a prediction? |
| Separate account limits · [Vorssaint](https://github.com/vorssaint/vorssaint-utils/releases) | Let users distinguish supported profiles in Settings and choose which allowance the bar shows. | Can a provider supply a stable, non-secret identity? Never combine anonymous observations by project or plan. |
| Project usage · [Claude Code Usage](https://github.com/ClaudeCodeUsage/ClaudeCodeUsage) | Add an optional project breakdown to Statistics for the selected period, with an unattributed group. | Current counting stores no project names or paths. Agree on opt-in, local identifiers, retention and deletion before collecting anything. |
| Test sessions · [Flux Island](notes/reference-adoption.md#how-the-reference-works) | Preview working, approval, failure and completion states with fictional events from Settings. | Can the preview stay isolated from live sessions, usage, notifications and real approval actions? |

## Provider limits to investigate

- **Cursor.** Recheck for a supported personal quota API or CLI before adding a badge. [Cursor’s support reply](https://forum.cursor.com/t/usage-api-cli-command/160967) describes the current gap.
- **OpenCode.** [OpenCode Go](https://opencode.ai/docs/console/go/#usage) offers an authenticated usage endpoint for Go plans.
  Explore an explicit user-run export that hands Bunlet only the result. Keep credentials out of Bunlet and do not
  treat Go limits as the balance of every model routed through OpenCode.

## Decisions still open

- **Pinned section.** Try a separate section only if finding pinned sessions inside large groups remains difficult.
  Preserve one row per session and keep pending requests ahead of pins.
- **Phone replies.** [Locked-screen replies](specs/actions/locked-screen-replies.md) adapts Flux Island’s Lark workflow
  to a proposed Telegram pairing. Review privacy, expiry and unlock behavior before any implementation.
- **Local skill history.** The [optional collector direction](specs/telemetry/skill-history.md) is accepted.
  Registration, retention and resource use still need review.

## Keep out of the island

The session list already handles attention. Leave out a second inbox, away summaries and an overview dashboard.
Keep tool-by-tool updates in details, review diffs and plans in the originating app, and avoid quota hover popups.
