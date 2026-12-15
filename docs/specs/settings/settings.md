---
summary: One adaptive Light/Dark macOS Settings window with General, Agents, Island & Display, Alerts & Sound, Pet, Shortcuts, Statistics and About pages.
---

# Settings

## How it works

**Settings** in the menu bar menu opens one native window with a sidebar. It opens at 840 × 600 points and can resize
down to 680 × 520 points. Rows keep controls inside the card by moving them below their labels when space is tight.
Opening Settings takes focus. It never runs Check, changes hooks or starts monitoring.

The sidebar lists General, Agents, Island & Display, Alerts & Sound, and Pet. Advanced contains Shortcuts and
Statistics. Bunlet contains About. Legacy page identifiers (`sound` → Alerts & Sound, `petsAndIcons` → Pet) still
resolve through `AppSettingsPage.fromSaved(_:)`, so Settings reopens the right page across upgrades.

- **General:**
  - System: launch at login.
  - Island Trigger: **Open by** Hover or Click, and, with Hover, **Hover delay** from 0 to 1.0 seconds in 0.1-second
    steps (default 0.2).
  - Sessions: **Clear quiet sessions after**.
  - Fallback Terminal: shown only when a manual fallback terminal application has been saved (sessions normally return
    directly to their detected terminal or app automatically), offering **Change…** and **Clear**.
  - **Quit Bunlet**, which quits as the menu bar's Quit does.
- **Agents:** one row per agent shows its badge, status dot, status text, chevron, divider and monitoring switch.
  Clicking any agent row drills directly into its connection setup, collapsible **Diagnostics** evidence and lifecycle
  actions (with **All agents** returning to the list). **Check** runs a read-only probe for the selected agent. Claude
  Code also shows **Usage Limits**, **Local Responses** and, while an old wrapper is left, **Old Status Line**. Codex
  shows **Codex approval location**. **Remove all hook configuration** sits below Session Monitoring.
  [Integration health](../sessions/integration-health.md) describes the evidence.
- **Island & Display:**
  - Island Location: which display shows the island, and **Show Notch**.
  - Visibility: **Always hide**, **Hide in fullscreen** (default on), **Hide when no sessions** and **Auto-hide at idle**
    (default off). [Session island](../notch/session-island.md) describes how each one hides and reveals the island.
  - Sizing (with a header **Reset** button): **Maximum panel height** (200 to 700 points), **Maximum panel width** (500
    to 800 points, default 724), and **Notch width** (0 to 30 points added to the closed pill, default 0). Saved values
    are kept.
  - The [activity bar](../notch/session-island.md#decisions) controls today's tokens, limit display, pace,
    presets and the order and visibility of readings. Balanced is the default. The preview uses sample data.
- **Alerts & Sound:**
  - Panel Alerts: expand when a session ends or when action is needed, focus-aware suppression, haptic feedback,
    collapse when the pointer leaves, and reminder duration (3, 5, 10 or 30 seconds).
  - Sound: sound on or off; while enabled, reveals **Volume** and one switch with preview button per event: app launch,
    session start, task complete, task fails and action needed. Each event uses its macOS sound by default. **Choose File** accepts
    WAV or AIFF files up to five seconds and 2 MiB. Preview and alerts share the same sound and volume.
    The island's sound button switches sound on or off too.
- **Pet:** represented by Bunlet's lionhead rabbit mark in the sidebar. Contains the **Show pet on desktop** switch, pet
  size from 50% to 150%, and the **Custom Pet** library. Users can import artwork or use **Create with AI** to copy
  a prompt and import a generated PNG. [Custom pet artwork](../pets/custom-artwork.md#decisions)
  describes the formats. Below Custom Pet, Idle, Play, Sleep, Running, Attention, Complete and Drag loop
  together for the selected pet. Missing poses show idle. Single-frame poses stay still.
  **Idle reactions** selects Quiet, Standard or Playful ([pet reactions](../pets/pet.md#decisions)).
  **Closed Island Icons** accepts one square PNG per state up to 1,024 pixels and 512 KiB.
  **Restore Default** removes Bunlet's copy of an icon or sound and restores the built-in choice.
- **Shortcuts:** the global shortcuts toggle the island and show or dock the pet. The pet shortcut starts unassigned.
  Panel shortcuts collapse, approve, always allow, deny, jump and switch sessions. Switch session is available while the island is open with at least two visible sessions.
- **Statistics** shows [token usage and Mac activity](../telemetry/statistics.md#decisions) with separate switches.
- **About:** Bunlet mark, version and **Check for Updates** ([software updates](software-updates.md)).

If part of Bunlet fails to start, Settings shows it with a Retry button. Preferences live in `UserDefaults`. The old
open-on-hover switch (`island.hoverToOpen`) is migrated once: on becomes Hover, off becomes Click.

The window follows macOS Light and Dark appearance natively, using a translucent `.sidebar` material (solid under Reduce
Transparency), semantic grouped cards with subtle hairline borders, and native SwiftUI controls.
[Settings design](#decisions) · [Interface direction](../../notes/companion-ui-direction.md)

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

- **Keep four activity presets visible.** Balanced is the default. Selecting Custom restores the saved layout or
  copies the current preset on first use. Only Custom shows the individual toggles and reordering controls. A separate
  reset would duplicate Balanced and risk erasing a saved layout. Sizing keeps its own Reset control.

- **Keep custom media local and optional.** Bunlet validates files before replacing its own copies under
  `Application Support/NotchPet/Media`. It stores one file per event or closed island state so users can move the
  originals. Missing or invalid files fall back to the built-in sounds and rabbit icons. Expanded rows keep their
  standard status icons. The pet shortcut starts unassigned to preserve existing app shortcuts. (2026-12-15)

- **Loop every pose in Pet settings.** Showing all seven poses together lets users compare the selected artwork
  without triggering desktop reactions. Each preview uses the pet's own timing. Playback stops when the page
  closes, the window is hidden or the Mac sleeps. Reduce Motion and Low Power Mode show still frames. (2026-12-15)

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
- **Use adaptive Light/Dark macOS Settings chrome, direct agent row drill-down, and consolidated 8-page navigation
  (supersedes 0037's forced-dark reference styling).** Adopting system appearance, translucent sidebar material, direct
  agent inspection, and folding visibility into Island & Display and sound into Alerts & Sound removes Electron port
  artifacts while preserving saved page identifiers. (2026-12-10)
- **0037. Use native SwiftUI controls for the reference 0.1.49 Settings layout and adjustable island controls.** The
  user wanted the look and daily-use options while integrations such as account sign-in and remote agents stayed
  outside scope. (forced-dark styling and 9-page split superseded 2026-12-10) (2026-11-30)
- **0046. Name the app source folder BunletApp and the two libraries AgentSetup and HookReplies.** These names identify
  their owners. A wider rename would disrupt callers for little gain. The app target, helpers, bundle ID and storage
  paths keep their existing names. (2026-12-04)
- **D7. Install and uninstall Pet, Notch and Agents from Settings.** The user initially wanted to choose which services
  run without separate downloads. Presentation switches alone would leave the work running (replaced 2026-11-12 by
  [0020](../pets/pet.md#decisions)). (2026-11-02)
