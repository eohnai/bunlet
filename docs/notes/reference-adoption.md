# Reference island and Bunlet

[Reference UI](reference-ui.md) gives measurements and interactions.
[Interface direction](#interface-direction) explains how Bunlet presents those interactions on macOS.
Bunlet copies no reference code, artwork or text. This note does not assess licensing.

## Source

Two builds were inspected. Nothing was launched, and no configuration or credentials were read.

- **0.1.25**, `Contents/Resources/app.asar` SHA-256
  `25bf9e27fb025668d193f8323b5151bfbc37d62b2bd87bae8101cabf41f8e758`. Selected files were extracted with REA into a
  scratch folder outside the repository and read as packaged source: `out/main/index.js`,
  `out/renderer/assets/IslandPanel-DSRHjja3.js`, its stylesheet `IslandPanel-CgVhWn8Q.css`, and
  `out/preload/chunks/ipc-EeO4Po2v.js`. Line numbers below refer to that build.
- **0.1.49** (`0.1.49-hotfix.cdbc983`, installed 2026-11-19), `app.asar` SHA-256
  `9d16361a7b253901cc9c6189836fb8a6324784f7d8d6a4f1aadc8251fa3f2d86`. The `out/` tree was copied from the archive
  into a scratch folder and read on 2026-11-30: the settings renderer `settings-Byog72vA.js` and its stylesheet
  `settings-ClRCIGfq.css`, `IslandPanel-DU8UemuQ.js`, `island-B1BMnq-R.js` and the English strings in
  `i18n-AOaMDZbc.js`. REA could not retain the whole 86 MB archive, so it analyzed only the three renderer files.
  [What changed in 0.1.49](#what-changed-in-0149) lists the differences. The user also supplied a screenshot of
  the 0.1.49 General page.

## How the reference works

**Agents and setup.** A coordinator registers one setup manager per agent: 14 built-in ones (including Claude, Codex,
Cursor, OpenCode, Kimi, Gemini, Copilot CLI and Hermes), plus plugin and custom agents (`hookManagers`,
`index.js:58935`). Each manager installs, checks and removes its own hooks. A generic adapter accepts hook-shaped events
from registered custom agents, but registration alone gives no replies, quota or navigation. Settings lists one row per
agent with a status dot and a switch. The reference reinstalls its hooks on every launch.

**Session list.** `isVisibleInIsland` (`IslandPanel-DSRHjja3.js:6`) always shows a session waiting for approval or an
answer. It hides child sessions, hides a hook-tracked session once it ends, and shows a hook-tracked Claude or Codex
session only after it has a user prompt. There is no unknown state. A sweep (`index.js:60900`) deletes sessions that
fail that filter, then any session not updated within `idleAutoCollapseMsecs`, 7 days by default, whatever its phase.
Rows show a phase icon, agent badge, title, terminal app, an elapsed timer from session creation, the latest prompt,
and current activity or the last reply. Hovering a row shows a delete button, and the top row has a clear-all button.

**Requests.** An approval card shows the tool name, details and, where supplied, a diff. Bridge-handled requests offer
deny and allow once. A persistent "allow always" appears only with permission suggestions. Terminal-native and cloud
modes send the user back to the owning interface. The question card supports several questions, single or multiple
choice, and custom text for some agents. Follow-up text works only for completed Claude or Codex sessions with a tmux,
iTerm or Apple Terminal target.

**Quota and tokens.** Codex quota comes from an App Server connection with retries and update notifications
(`QuotaService`, `index.js:47476`). Claude quota comes from a bash wrapper around the user's status line
(`buildStatusLineScript`, `index.js:41429`). The wrapper saves `.rate_limits` to a cache file with `jq`, then runs the
original command. `loadClaudeQuota` (`index.js:47104`) reads that file and accepts `used_percentage` or `utilization`.
Token statistics come from reading transcripts: `collectTokenUsage` (`index.js:30443`) sums per-message usage for
Claude, Codex, Cursor and OpenCode, and `applyBaselineDiff` (`index.js:30908`) records only the growth per session.

**Quota badges.** `AgentQuotaCell` (`IslandPanel-DSRHjja3.js:245`) shows the logo and one window, 5-hour if valid,
else 7-day, with percent used colored red from 80, yellow from 50 and green below. A badge with no valid window shows
only the logo. The badge row can grow under the notch, because nothing measures the cutout. Today's token count sits on
the right with the panel buttons, and clicking it opens Statistics.

**Other behavior.** A completion does not open the panel while another session waits on a request
(`hasBlockingSession`, `index.js:60815`), and interrupts, session ends and loop iterations never open it. Focus
suppression applies per session, matching its host app and, when known, its tab. A status hint in the panel's top row
opens the matching Settings tab when a connection breaks. Sounds play from a user folder seeded with defaults. There is
a first-launch welcome window, a hidden debug window that plays scenarios, and an interface language switch.

**Pet.** The pet has its own window. Entering pet mode hides the island, and dropping the pet over the island's
location restores it. Artwork is a PNG with seven rows (idle, play, sleep, running, attention, complete, drag) of
square cells. A user PNG overrides the bundled one.

**Not for Bunlet.** Sign-in services, cloud agents, Feishu notifications (see [0038](../specs/actions/locked-screen-replies.md#decisions) for a proposed Telegram alternative), telemetry upload, forced updates, remote SSH
hosts, completion guessed from transcripts or process checks after 120 to 180 seconds of silence, and restoring old
sessions at startup.

## What changed in 0.1.49

The island itself looks and behaves as above. The changes are in Settings and in a few island cards. These facts come
from the packaged code and its English strings. None was observed on screen except the General page in the user's
screenshot.

**Settings pages.** The sidebar now reads: General, Agents, Extensions, Model service, notify, Skills, Display, Pets and
icons, Sound and Lark. Advanced contains Shortcuts, Data collection and Remote SSH. Flux contains Statistics and About. An
account row sits at the bottom of the sidebar. [Reference UI](reference-ui.md#settings-window) gives the layout and
every page's rows.

**New or changed settings.**

- **Open by hover or click.** A Hover / Click segmented control replaces the open-on-hover switch. With Hover, a
  **Hover delay** slider sets the wait from 0 to 1.0 seconds in 0.1-second steps, default 0.2 seconds. The slider is
  hidden with Click.
- **Always hide** now keeps the island hidden until the pointer hovers its spot, which reveals it.
- **Hide in full screen** applies on displays without a notch, when the menu bar is hidden. Hover reveals the island.
- **Auto-hide at idle** hides the island after 1 minute without agent activity and shows it again on the next activity.
- **Quit** row in General: "Close all windows and quit the app".
- **notify page.** Expand when a session ends, expand when action is needed, auto-dismiss time (Esc dismisses),
  focus-aware suppression, haptic feedback, collapse on mouse leave and idle-session clean-up (30 minutes, 1, 2, 6, 12
  or 24 hours, 7 days) moved here from General. New: **Follow the system Do Not Disturb mode**, which reads macOS Focus
  status (it needs the Communication Notifications permission and shows a status: reading, unsupported, missing
  permission, waiting, denied, restricted, unknown) and then stops opening the panel and playing sounds. Also new: do not
  disturb during Lark meetings.
- **Display.** "Panel size" with **Maximum panel height** (320 to 600, step 10, default 540) and a new **Maximum panel
  width** (500 to 800, default 740), plus Reset. "Notch size" with **Notch width**, which adds 0 to 30 to the closed
  pill's width (0 is the default width). Island location and top info items are unchanged.
- **Pets and icons page.** Pet size (50 to 150%), a shortcut to show or hide the pet, a custom pet folder and a pet
  market. "Dynamic Island Icon" replaces the island's state icons (idle, running, attention, completed) with the user's
  own square PNG or SVG of at most 512 KB, each with Edit, Apply and Reset All. Hints say: press and hold the icon to
  drag the pet out, click the pet three times to send it back, or drag it onto the island.
- **Sound.** Custom sound effects come from a folder: replace the files, with an Open folder link.
- **Agents.** A per-agent approval mode (approve in Flux Island, in the terminal, or auto-approve) for Codex, TRAE CLI
  and GitHub Copilot CLI, and an agent diagnosis panel.

**Reply via Lark when the screen is locked.** The Lark page links the island to a Lark bot through the reference's
company backend, after an account sign-in and device binding. With its switch on, the app listens for the system's
lock and unlock events. On lock it sends each session waiting for approval or an answer to Lark, then forwards new
requests and completions while the screen stays locked. A reply in Lark calls the same approve, deny and answer paths
as the island. The first reply wins and later ones are ignored. While locked it also routes Codex approvals that are
set to the terminal through its own channel. On unlock it hands those back to the terminal, marks their Lark messages
as handled on the computer and shows the island's request list again. The page names TRAE CLI, Claude Code and Codex
as supported.

**Island.** Approval cards add "Auto-accept edits" and "Review edits manually". The plan card offers Accept plan and
Reject plan. A completed card adds "Keep asking", which continues the session through Terminal or iTerm automation
permission. A failed turn shows "Task terminated abnormally". Clicking a quota badge switches between remaining and
used. A new **Home** view in the island holds widgets the user adds, moves and resizes, such as today's statistics and
an inbox of island notifications.

## How Bunlet compares

| Behavior | Bunlet | Notes |
| --- | --- | --- |
| One switch per agent, automatic setup and repair | Adopted | [0023](../specs/sessions/monitoring-controls.md#decisions), [0024](../specs/sessions/codex-setup.md#decisions). Codex hook review is kept. |
| Session listing rules and 7-day sweep | Adopted, except that waiting requests are never removed | [0032](../specs/notch/session-island.md#decisions). Neither has an unknown state ([0035](../specs/sessions/session-state.md#decisions)). |
| Delete one row, clear all | Adopted | [0030](../specs/notch/session-island.md#decisions) |
| Completion waits behind requests, per-session focus check | Adopted, app-level only | 0030 |
| Claude failed-turn sound | Adopted | 0030 |
| Allow once, deny, allow always, answers, follow-ups | Adopted through verified channels | [Local responses](../specs/actions/local-responses.md). Typed follow-ups only for Otty and tmux. |
| Status-line wrapper for Claude quota | Not adopted | Bunlet asks Claude Code for the limits, which also covers the desktop app ([0041](../specs/usage/claude-allowance.md#decisions)). |
| Quota badges | Adopted with differences | Bunlet shows percent left by default, keeps the [last quota reading](../specs/notch/allowance-strip.md#last-reading-and-hover-details), fits each side of the notch, and moved today's tokens to the right. |
| Token counts from transcripts | Adopted for Claude Code and Codex, off by default | Bunlet reads only token counts and sends nothing ([0040](../specs/telemetry/statistics.md#decisions)). |
| Pet mode, seven-row sprite sheets | Adopted | [0020](../specs/pets/pet.md#decisions), [custom artwork](../specs/pets/custom-artwork.md) |
| Elapsed timer | Different | Bunlet times the current prompt, not the whole session. |
| Status hint, replaceable sounds, welcome window, debug scenarios, language switch | Not decided | Candidates. The debug window would make on-screen checks easier. |
| Skipping auto-open for interrupts | Not checked | Unknown whether an interrupt reaches Bunlet as a completion. |
| 0.1.49 Settings look and page layout | Adopted | [0037](../specs/settings/settings.md#decisions) |
| Hover or click, hover delay, auto-hide at idle, hover to reveal, panel width, notch width, Quit | Adopted | 0037 |
| Follow Focus / Do Not Disturb, custom island icons, custom sound folder, pet shortcut | Not adopted | 0037. Candidates for a later decision. |
| Auto-accept edits, plan card, Keep asking through Terminal or iTerm, quota badge click, per-agent approval mode | Not adopted | 0037. Bunlet keeps its verified reply channels and its usage setting. |
| Island Home widgets, Lark meetings, extensions, model services, skills, data collection | Not adopted | Outside a personal notch companion |
| Reply via Lark when the screen is locked | Proposed with Telegram in place of Lark | [0038](../specs/actions/locked-screen-replies.md#decisions) |

## Interface direction

The [island](../specs/notch/session-island.md#decisions) and [Settings](../specs/settings/settings.md#decisions)
use Bunlet's Warm Hardware Companion design.

### Session and quota states

- Give each session state a distinct appearance and a native label. Omit Unknown.
- Show the last quota reading and its age in the popup. Missing data must never look like zero remaining.
- Show monitoring, hook connection, health checks and session activity separately.
  An agent can be connected without an active session.
- Show only actions the channel supports. Tell users when they need to reply in the terminal.

### Layout and motion

- Use `#000` around the notch. Use warm obsidian and stone ivory inside, with WCAG AA contrast or better.
  Use warm accent colors to indicate state.
- Support Light and Dark appearances in Settings. Use native `.sidebar` material and grouped cards.
  Open agent details directly from the agent row. Respect Reduce Transparency.
- Preserve velocity when reversing a SwiftUI spring during island or pet panel movement.
  Match the pull distance 1:1 before the pet detaches. Highlight the dock target on return.
  Tie trackpad feedback to the action. Respect Reduce Motion.
- Keep project headings close to compact rows. Distinguish hover from selection.
  Show a summary of tool inputs and let users expand the raw JSON.
  Distinguish primary, secondary and deny buttons and show their keyboard shortcuts.
  New events must leave keyboard focus in place.

### Brand

The white lionhead rabbit mark (`BunletMark`) appears in the closed pill, session rows, empty state, menu bar and Settings.
Its ears indicate idle, working, attention, response-ready and failed states.
The [desktop pet](../specs/pets/pet.md#decisions) is the animated White Holland Lop.

### How to review UI changes

Use the Impeccable skill in Operate mode. Check whether users can identify the state and finish the task with familiar controls.
Review the design against Apple's Human Interface Guidelines and *Designing Fluid Interfaces*.
Keep native labels, keyboard controls and focus behavior. Check Reduce Motion and Reduce Transparency.
The user excludes VoiceOver testing from acceptance.
