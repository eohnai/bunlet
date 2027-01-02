---
summary: Each session row shows its agent, folder, prompt timer and previews. A waiting approval shows its preview and buttons in the row.
---

# Session rows

## Behavior

A row has a 30-point phase icon, the agent badge in its color (Codex, Claude Code, Cursor, Antigravity or OpenCode), a short session ID when two sessions share a folder, and a timer.
The project heading supplies the folder name in project groups. Flat lists, agent groups and the monitor show it in the row. Each agent has a bundled logo beside its name.
The floating monitor uses the same badge. Open the ellipsis to see **Runs in**
when Bunlet can identify the terminal or app. For tmux this shows tmux because the outer app can be stale.
The prompt appears below the headline. A completed turn adds its reply preview ([0019](#decisions)). Paths inside the session
folder are shown relative to it. A failed Claude or Antigravity turn shows **Failed** ([antigravity-setup](../sessions/antigravity-setup.md#decisions)).

The phase icon is Bunlet's [Holland Lop mark](session-island.md#decisions): calm sky blue with a soft breath while working,
warm amber with lifted ears while waiting for an approval or answer, emerald with smiling eyes when the response is ready,
and coral red with a drooped ear when the turn failed ([0035](../sessions/session-state.md#decisions)).
Status words appear only for failed (red) and ended. Every state is still in the row's accessibility label.

Hovering highlights the row. The selected row has a border.
Clicking a row jumps to the session's terminal or app ([pane navigation](../sessions/pane-navigation.md)) and collapses
the island. On hover or selection, buttons at the right toggle full path, session ID and update time (`ellipsis`) or remove the
row from the list (`trash`).

A row with a waiting request gets an amber border, which outranks the selection border ([decisions](#decisions)).
The island and the floating monitor use the same row. An approval with a verified [local channel](../actions/local-responses.md)
adds one preview line below the prompt: the command (`$ git push origin main`), the tool and file path
(`Edit src/login.ts`), URL or search, else the tool name. A long line is cut in the middle so its end stays visible, and a chevron expands it to selectable text. Below it
are **Allow once**, **Always allow** (only when Claude sends suggestions, as a quiet outline button whose tooltip names
the rule it saves) and **Deny** where it affects only one request. OpenCode offers **Allow once**. The open-arrow button returns the request to the agent and opens the session when navigation is available. Decision buttons keep the island open. After a click, the row echoes the choice, for example `Allowed once`. The amber
border goes at the same time, and no **Open in** line appears. An uncertain delivery brings both back. The approval leaves the row when the
session [closes the request](../sessions/session-state.md#behavior). One that expired or was answered in the terminal also leaves.

On an approval row the rabbit is level with the agent name. The prompt stays muted, and the command below it is 12 points in
the primary color. The gap is 6 points within a request and 12 between requests. The buttons share one height, fit their
labels and start under the command. In a narrow host they share the width. OpenCode's sent status names its plugin,
because the plugin checks the request again before it answers.

A [Bunlet tool question](../actions/local-responses.md#decisions) appears above the sessions with the agent name, short request ID and **Answer**. A verified Claude Code or OpenCode question shows a preview and **Answer** in the island. A question without a local channel, or an approval Bunlet cannot answer, adds one line instead: the question or tool name and **Open in** followed by the agent name, with an open-arrow icon. Without navigation it says **Review in**. Click the row to return to the session and answer there.

**Workspace and activity.** Opening a row in a visible list, starting a turn or toggling details refreshes the
local branch. Linked checkouts show **Worktree**. Detached HEAD shows a short commit ID. If Git metadata is
missing or unavailable, no branch appears. Claude context remaining appears only for an explicit whole percentage.
Ordinary lifecycle hooks may omit it. The ellipsis opens the path, session ID, project pin and up to eight
recent changes with times, tools and running child counts. Right-click to pin the project and for [alert controls](attention.md).

## Requirements

- The timer starts at the turn's `UserPromptSubmit` and stops at its final duration on `Stop`. It is computed from
  millisecond timestamps and hidden for idle, ended and turnless sessions.
- The island and full pet monitor update running timers once per second while open. Compact monitor rows omit the timer.
- A row shows at most one line of a request's tool input: the preview of an approval Bunlet can answer. Other requests
  show only the tool name.

## Open work

- [x] Remove an answered approval from the row once the agent continues or its turn ends, with no **Open in** line for a
  request the user just answered.
- [x] Send **Deny**, then **Allow once**, to a real Claude session. Check the row clears when Claude continues, and a second
  `Bash` request after **Deny** shows its buttons.
- [x] Apply the [approval row layout](#decisions): align the rabbit with the headline, show the command at 12 points in
  the primary color and mute the prompt above it, leave 6 points within a request and 12 between requests, give every button the
  same height, and shorten the sent status to the choice, for example **Allowed once**.
- [ ] Open two sessions in one folder and check the short IDs distinguish them.
- [ ] Finish one turn while another runs and check only the active timer keeps advancing.
- [ ] Trigger a Claude approval and a Claude question. Check the approval shows one preview line and its buttons, the question
  shows one terminal line by default, both rows have an amber border, and clicking a button does not leave the island.
- [ ] Trigger a failed Claude turn and check the row shows the red rabbit mark and **Failed**.
- [ ] Decide whether Escape in an approval row should leave the approval open. Today it withdraws it.
- [ ] Decide whether the row should show the rule **Always allow** saves. Today only the tooltip names it.

## Decisions

- **Do not say that an approval timed out.** After 60 seconds the buttons go and the row says **Open in** and the agent
  name. That line already tells the user what to do, and the reason would not change it. (2027-01-03)
- **Let the open arrow withdraw the approval.** If the session does not open, the agent still asks in its own window.
  The user judged the gain too small for a change. (2027-01-03)
- **Name the tool before a file path.** The row showed only `src/login.ts`, so the user could not tell whether the agent
  would read, edit or overwrite the file. The tool name fits the same line. (2027-01-02)
- **Align the rabbit with the headline on approval rows.** A centered rabbit drifts away from the agent name as requests
  make the row taller. Other rows stay centered, including the [question row](#decisions). (2027-01-01)
- **Keep approval buttons on the left, under the command.** Right-aligned buttons match Mac dialogs, but they sit far from
  a short command and closer to the trash button. (2027-01-01)
- **Show the reply preview once.** Selecting a completed session used to repeat its prompt and reply in a
  **Response ready** card below the row. Keep the one-line preview in the row so selection does not resize the panel.
  Click the row to return to the session. (2026-12-15)
- **Keep Always allow quiet and name its rule.** It is the only choice that saves a lasting rule. This decision also
  covered keycaps, which went with the [shortcuts](session-island.md#decisions) on 2027-01-02. (2026-12-16)
- **Align the question row as one card.** Center the pet across the entire card on a shared leading column with `12`-point continuous corners and `10`/`12`-point padding so `Answer` aligns with the header controls and clears the muted prompt cleanly. Clicking anywhere on the question row opens the question; only the header navigates.
- **Keep the question form out of the row.** The separate request cards repeated the session's
  identity and took several lines each. An approval now adds one preview line and its three buttons to its own row, so
  the user still sees what they approve. A question form needs room for up to four questions and their options, which a
  row cannot give. Opted-in users open a dedicated island page ([local responses](../actions/local-responses.md#decisions)).
  The full raw input and expanded commands are no longer shown in Bunlet. An amber border marks any row that waits.
  (2026-12-15)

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

- **0019. Show short previews of the latest prompt and reply from hooks.** Bounded previews extend metadata-only events without storing conversation logs.
  [0040](../telemetry/statistics.md#decisions) permits transcript reads solely for token counts. (2026-11-12)
- **D3. Let read-only views observe stores and use pure formatting. Add presentation models for owned workflow state.**
  One model per view repeats state and risks stale copies. Use a model for async actions, drafts or validation.
  `ObservableObject` was [replaced 2026-10-31](desktop-recovery.md#decisions). (2026-10-30)
- **0025. Show Claude subagents as a parent-row count.** Separate
  rows would split that activity from the session it belongs to. ^[inferred] (2026-11-16)

See the [island UI decision](session-island.md#decisions) for layout rules.
