---
summary: One native Settings window with General, Agents, Notifications, Display, Pets and Icons, Sound, Shortcuts, Statistics and About pages.
---

# Settings

## How it works

**Settings** in the menu bar menu opens one native window with a sidebar. It opens at 840 × 600 points and can resize
down to 680 × 520 points. Rows keep controls inside the card by moving them below their labels when space is tight.
Opening Settings takes focus. It never runs Check, changes hooks or starts monitoring.

The sidebar lists General, Agents, Notifications, Display, Pets and Icons and Sound; then Shortcuts and Statistics under
"Advanced"; then About under "Bunlet". Each page keeps the raw value it had before 0037, so the last page opened still
reopens.

- **General:**
  - System: launch at login.
  - Expand: **Open by** Hover or Click, and, with Hover, **Hover delay** from 0 to 1.0 seconds in 0.1-second steps
    (default 0.2).
  - Visibility: **Always hide**, **Hide in fullscreen** (default on), **Hide when no sessions** and **Auto-hide at idle**
    (default off). [Session island](../notch/session-island.md) describes how each one hides and reveals the island.
  - Terminal: the preferred terminal app.
  - Hooks: **Remove all hook configuration**.
  - **Quit Bunlet**, which quits as the menu bar's Quit does.
- **Agents:** one row per agent shows its status and a monitoring switch. **Connection Settings** opens the setup view
  with an agent selector, evidence and lifecycle actions. **Check** runs a read-only probe for the selected agent.
  Claude Code also shows usage forwarding and local response controls. Codex shows its approval location.
  **All agents** returns to the list. [Integration health](../sessions/integration-health.md) describes the evidence.
- **Notifications:**
  - Behavior: expand when a session ends or when action is needed, focus-aware suppression, haptic feedback, collapse
    when the pointer leaves, and reminder duration (3, 5, 10 or 30 seconds).
  - Sessions: **Clear quiet sessions after**.
- **Display:**
  - Island Location: which display shows the island, and **Show Notch**.
  - Panel Size: **Maximum panel height** (200 to 700 points) and **Maximum panel width** (500 to 800 points, default
    724), with **Reset** for both.
  - Notch Size: **Notch width**, 0 to 30 points added to the closed pill, with a default of 0. Saved values are kept.
  - Top Info Items: Claude Code and Codex usage limits, today's tokens, and whether usage shows percent left or used.
- **Pets and Icons:** a **Show pet on desktop** switch, pet size from 50% to 150%, and a **Custom Pet** section.
  It shows the current artwork and offers a pet chooser when imports are available. **Import** opens the three formats.
  [Custom pet artwork](../pets/custom-artwork.md) describes the formats.
- **Sound:** sound on or off, volume, and one switch per event: app launch, session start, task complete, task fails
  and action needed. Sounds are macOS system sounds. The island's sound button switches sound on or off too.
- **Shortcuts:** seven rebindable shortcuts: toggle the island, collapse, approve, always allow, deny, jump and switch
  session. Switch session is available while the island is open with at least two visible sessions.
- **Statistics:** [token statistics](../telemetry/statistics.md).
- **About:** version and **Check for Updates** ([software updates](software-updates.md)).

If part of Bunlet fails to start, Settings shows it with a Retry button. Preferences live in `UserDefaults`. The old
open-on-hover switch (`island.hoverToOpen`) is migrated once: on becomes Hover, off becomes Click.

**Look.** The window follows the reference's 0.1.49 Settings
([0037](../../decisions/0037-revamp-settings-to-match-reference-0-1-49.md),
[reference UI](../../notes/reference-ui.md#settings-window)):
- a 190-point sidebar with SF Symbols line icons and a gray selected item;
- normal-case section headers and smaller type;
- 10-radius cards with inset dividers;
- segmented controls for two-way choices.

Settings stays dark.

**Name.** The app is called Bunlet ([0016](../../decisions/0016-use-bunlet-name.md)). Internal names stay as they were:
the bundle identifier `local.notchpet.dev`, the `NotchPet` executables, resource names, preference keys and the
`NotchPet` folder in Application Support.

## Delivered

- [x] Provide native Settings pages for agent monitoring, island behavior, pet artwork, shortcuts and statistics.

## Open work

- [ ] Open Settings by keyboard, move focus between pages and controls, and check dismissal.
- [ ] Compare each page with the reference screenshots and exercise its controls in the running app.
- Launch at login may be refused for a development build run from a temporary folder. Settings shows the reason.

## Decisions

[0016](../../decisions/0016-use-bunlet-name.md),
[0021](../../decisions/0021-settings-scope.md),
[0022](../../decisions/0022-close-reference-settings-gaps.md),
[0037](../../decisions/0037-revamp-settings-to-match-reference-0-1-49.md).
