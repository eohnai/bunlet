---
summary: One native Settings window with General, Agents, Notifications, Display, Pets and Icons, Sound, Shortcuts, Statistics and About pages.
---

# Settings

## How it works

**Settings** in the menu bar menu opens one native window with a sidebar. It opens at 840 × 600 points and can resize
down to 680 × 520 points. Rows keep controls inside the card by moving them below their labels when space is tight.
Opening Settings takes focus. It never runs Check, changes hooks or starts monitoring.

The sidebar lists General, Agents, Notifications, Display, Pets and Icons, and Sound. Advanced contains Shortcuts
and Statistics. Bunlet contains About. Page identifiers from before decision 0037 still work, so Settings can
reopen the last page you used.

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
  Claude Code also shows **Usage Limits**, **Local Responses** and, while an old wrapper is left, **Old Status Line**.
  Codex shows **Codex approval location**.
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

The dark window follows the reference's 0.1.49 Settings. It uses a 190-point sidebar with SF Symbols line icons,
a gray selection, and smaller section headers in sentence case. Cards have 10-point corners and inset dividers.
Two-way choices use segmented controls. [Settings design](#decisions) · [Reference UI](../../notes/reference-ui.md#settings-window)

The visible name is Bunlet. The app uses bundle identifier `local.notchpet.dev`, the `NotchPet` executables,
the existing resource names and preference keys, and the `NotchPet` folder in Application Support.
[Naming decision](#decisions)

## Delivered

- [x] Provide native Settings pages for agent monitoring, island behavior, pet artwork, shortcuts and statistics.

## Open work

- [ ] Open Settings by keyboard, move focus between pages and controls, and check dismissal.
- [ ] Compare each page with the reference screenshots and exercise its controls in the running app.
- Launch at login may be refused for a development build run from a temporary folder. Settings shows the reason.

## Decisions

- **0016. Use Bunlet and Bunlet.app as the visible product and bundle names.** The name emphasizes the pet. Keeping
  internal identities avoids migrating existing preferences, assets and hooks. Decision 0046 allows the two library
  renames. (2026-11-06)
- **0021. Build the reference settings that affect daily use.** General, Agents, Display, Sound, Shortcuts and About
  covered the user's personal workflow without maintaining every reference page. Later decisions revise the page list
  and controls. (2026-11-12)
- **0022. Add welcome setup, rebindable shortcuts and the missing approval, visibility and quota controls.** The user
  wanted these specific reference affordances after comparing the two apps.
  [0029](../sessions/monitoring-controls.md#decisions), [0032](../notch/session-island.md#decisions) and 0037 revise
  setup, listing and layout. (2026-11-16)
- **0037. Use native SwiftUI controls for the reference 0.1.49 Settings layout and adjustable island controls.** The
  user wanted the look and daily-use options while integrations such as account sign-in and remote agents stayed
  outside scope. (2026-11-30)
- **0046. Name the app source folder BunletApp and the two libraries AgentSetup and HookReplies.** These names identify
  their owners. A wider rename would disrupt callers for little gain. The app target, helpers, bundle ID and storage
  paths keep their existing names. (2026-12-04)
- **D7. Install and uninstall Pet, Notch and Agents from Settings.** The user initially wanted to choose which services
  run without separate downloads. Presentation switches alone would leave the work running (replaced 2026-11-12 by
  [0020](../pets/pet.md#decisions)). (2026-11-02)
