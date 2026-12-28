# Bunlet roadmap

Bunlet should answer three questions at a glance. Which session needs me? Where do I return to it?
Am I likely to run out of quota? Keep detail in the session's **…** menu or Statistics so a busy island stays readable.

This is a proposed order for follow-up work. The [feature specs](specs/README.md) record accepted decisions.

## Next up

### 1. Keep approvals and questions consistent across agents

Use the same [local response controls](specs/actions/local-responses.md#decisions), session identity checks and handoff
wherever the agent supports them. Check Codex question
routing and the available Grok Build and Antigravity permission channels before offering more actions.
Verify each integration with fictional requests and repeat the supported flows in real sessions.

### 2. Count Cursor and OpenCode tokens when the source is reliable

Start with Cursor, then validate OpenCode separately.

- With local counting enabled, include dated, attributable usage in the existing daily totals and model breakdown.
  Reopening a transcript or correcting a counter must not count the same response twice.
- Label partial coverage. A day without measurements stays unknown. Show estimated cost only for priced usage.
- Check the source against [token counting and privacy rules](specs/telemetry/statistics.md) before expanding coverage.
  A local token count cannot establish the remaining subscription allowance.

### 3. Keep one task together across reviews and subagents

Extend [session identity](specs/sessions/session-state.md) only when the agent supplies a reliable parent link.

- Keep one parent row with a running child count. Open **…** to inspect child activity or jump to its source.
- A child waiting for input must remain reachable even if the parent finishes or its group is collapsed.
  A child finishing must never mark the parent done. Keep unrelated sessions in the same folder separate.

### 4. Make alert suppression specific to the active session

Use [verified navigation targets](specs/sessions/pane-navigation.md) to distinguish two sessions
in one terminal. If pane A is visible and pane B needs approval, B should still alert. Test foreground, background
and unknown targets separately. Preserve the user's mute, snooze and Focus choices.

## Explore after that

| Idea | What it would add to Bunlet | Question to resolve first |
| --- | --- | --- |
| Quota details in Statistics | Compare short and weekly windows, reset times, reading age and estimated time to exhaustion. Keep detailed forecasts in Statistics. | When is a reading too stale or a window too new to show a prediction? |
| Separate account limits | Let users distinguish supported profiles in Settings and choose which allowance the bar shows. | Can a provider supply a stable, non-secret identity? Never combine anonymous observations by project or plan. |
| Project usage | Add an optional project breakdown to Statistics for the selected period, with an unattributed group. | Current counting stores no project names or paths. Agree on opt-in, local identifiers, retention and deletion before collecting anything. |
| Test sessions | Preview working, approval, failure and completion states with fictional events from Settings. | Can the preview stay isolated from live sessions, usage, notifications and real approval actions? |

## Provider limits to investigate

- **Cursor.** Recheck for a supported personal quota API or CLI before adding a badge. [Cursor's support reply](https://forum.cursor.com/t/usage-api-cli-command/160967) describes the current gap.
- **OpenCode.** [OpenCode Go](https://opencode.ai/docs/console/go/#usage) offers an authenticated usage endpoint for Go plans.
  Explore an explicit user-run export that hands Bunlet only the result. Keep credentials out of Bunlet and do not
  treat Go limits as the balance of every model routed through OpenCode.

## Pinned sessions

Try a separate section only if finding pinned sessions inside large groups remains difficult.
  Preserve one row per session and keep pending requests ahead of pins.

## Island pages

Verify navigation, [Tokens](specs/notch/token-page.md) and [System graphs](specs/notch/system-graphs.md) on a Mac.
Verify [Keep Awake](specs/notch/keep-awake.md) across sleep and quit. Temperature sensors and closed lids remain open.

## Keep out of the island

The session list shows which requests need attention. Leave out a second inbox, away summaries and an overview dashboard.
Keep tool-by-tool updates in details, review diffs and plans in the originating app, and avoid quota hover popups.

## Replies while locked

Decision 0038 remains open (2026-11-30). Bunlet currently handles [replies locally](specs/actions/local-responses.md).
One proposal would add an optional Telegram bot, off by default. It would let users reply without running a server.

- **Pairing.** Paste a BotFather token into Settings. Save it in Keychain and show only the last four characters.
  Confirm a one-time code in a private chat, then accept messages and button presses only from that chat. Unpair
  removes the token and chat ID.
- **While locked.** Forward pending and incoming Claude permission requests and questions, plus Codex permission
  requests when **Codex approval location** is Bunlet. Show the agent, folder, tool and bounded request details. Offer **Allow once**,
  **Deny**, Claude's **Always allow** when available, and buttons for single-choice questions. Multiple-choice and
  text answers stay on the Mac.
- **Reply checks.** Each button carries a random, single-use ID without request details. Check the session, turn and
  pending request as for a local reply. The first valid answer wins. Remove the buttons after the answer and mark
  stale presses as already handled.
- **Expiry and unlock.** The current hook ceiling is 75 seconds. The proposal raises it to 10 minutes with a margin
  while locked and gives a pending request the ordinary 60-second rule when unlocked. Disable Telegram buttons on
  unlock. A sleeping Mac sends nothing.
- **Network and privacy.** Poll Telegram only while pairing or waiting for a forwarded reply. Telegram receives
  folder names and request details over bot chats that lack end-to-end encryption. A stolen bot token can expose
  updates and let someone edit messages. Explain those risks beside the switch and revoke a leaked token in BotFather.

Follow-ups, completion notices, unlocked forwarding, group chats and requests configured for terminal-only approval
stay outside the proposal.

Before deciding, compare local replies, notifications alone and one paired chat.
Check both providers' hook timeouts, macOS lock events and real Codex permission replies.
Forwarding can expose private data and keep an agent waiting longer.

## Local skill history

Bunlet has no collector today. Decision D2 accepts an optional local collector because the app cannot record runs
while closed (2026-10-30). Implementation still needs approval.

Ship the collector with Bunlet. Keep a bounded SQLite history on the Mac and discard duplicate events.
Pet mode must work without it. Leave quota refresh and local replies with their current owners.
Review registration, shutdown, communication between processes, event fields and retention before implementation.
Test next-task, debug-issue and checkpoint in agent-skills. Measure both processes against the
[resource budgets](specs/notch/resource-efficiency.md).
