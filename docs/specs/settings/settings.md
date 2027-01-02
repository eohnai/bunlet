---
summary: One adaptive Light/Dark macOS Settings window with General, Agents, Island & Display, Alerts & Sound, Pet, Statistics and About pages.
---

# Settings

## Behavior

**Settings** in the menu bar menu opens one native window with a sidebar. It opens at 840 × 600 points and can resize
down to 680 × 520 points. Rows keep controls inside the card by moving them below their labels when space is tight.
Opening Settings takes focus. It never runs Check, changes hooks or starts monitoring.

The sidebar lists General, Agents, Island & Display, Alerts & Sound, and Pet. Advanced contains
Statistics. Bunlet contains About. Legacy page identifiers (`sound` → Alerts & Sound, `petsAndIcons` → Pet) still
resolve through `AppSettingsPage.fromSaved(_:)`, so Settings reopens the right page across upgrades. A removed page opens General.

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
  actions (with **All agents** returning to the list). **Check** runs a read-only probe for the selected agent. Every agent shows **Local Responses** with [approval controls or native guidance](../actions/local-responses.md#decisions).
  Every agent shows **Answer questions in Bunlet**, off by default. Codex, Grok Build and Antigravity show **Copy MCP configuration** for manual setup.
  Claude Code also shows **Usage Limits** and, while an old wrapper is left, **Old Status Line**. **Remove all hook configuration** sits below Session Monitoring.
  [Integration health](../sessions/integration-health.md) describes the evidence.
- **Island & Display:**
  - Island Location: which display shows the island, and **Show Notch**.
  - Visibility: **Always hide**, **Hide in fullscreen** (default on), **Hide when no sessions** and **Auto-hide at idle**
    (default off). [Session island](../notch/session-island.md) describes how each one hides and reveals the island.
  - Sizing (with a header **Reset** button): **Panel height** (200 to 700 points, default 280), **Maximum panel width** (500
    to 800 points, default 724), and **Notch width** (0 to 30 points added to the closed pill, default 0). Saved values
    are kept.
  - [Session quotas](../notch/session-island.md#decisions) controls the row, agent visibility, order, limit display and pace.
    The preview uses sample data.
- **Alerts & Sound:**
  - Panel Alerts: expand when a session ends or when action is needed, focus-aware suppression, haptic feedback,
    collapse when the pointer leaves, and reminder duration (3, 5, 10 or 30 seconds).
  - [Agent Alerts and Focus](../notch/attention.md) control which sessions can interrupt you.
  - Sound: turn sound on or off. Turning it on reveals **Volume** and one switch with preview button per event: app launch,
    session start, task complete, task fails and action needed. Each event uses its macOS sound by default. **Choose File** accepts
    WAV or AIFF files up to five seconds and 2 MiB. Preview and alerts share the same sound and volume.
    The island's sound button switches sound on or off too.
- **Pet:** represented by Bunlet's [Holland Lop mark](../notch/session-island.md#decisions) in the sidebar. Contains the **Show pet on desktop** switch, pet
  size from 50% to 150%, and the **Custom Pet** library. Users can import artwork or use **Create with AI** to copy
  a prompt and import a generated PNG. [Custom pet artwork](../pets/custom-artwork.md#decisions)
  describes the formats. Below Custom Pet, Idle, Play, Sleep, Running, Attention, Complete and Drag loop
  together for the selected pet. Missing poses show idle. Single-frame poses stay still.
  **Idle reactions** selects Quiet, Standard or Playful ([pet reactions](../pets/pet.md#decisions)).
  **Closed Island Icons** accepts one square PNG per state up to 1,024 pixels and 512 KiB.
  **Restore Default** removes Bunlet's copy of an icon or sound and restores the built-in choice.
- **Statistics** shows [token usage and Mac activity](../telemetry/statistics.md#decisions) with separate switches.
  Enable [Show builds and reviews](../notch/developer-status.md) to display results from local helpers.
- **About:** Bunlet mark, version and **Check for Updates** ([software updates](software-updates.md)).

If part of Bunlet fails to start, Settings shows it with a Retry button. Preferences live in `UserDefaults`. The old
open-on-hover switch (`island.hoverToOpen`) is migrated once: on becomes Hover, off becomes Click.

The window follows macOS Light and Dark appearance natively, using a translucent `.sidebar` material (solid under Reduce
Transparency), semantic grouped cards with subtle hairline borders, and native SwiftUI controls.
[Settings design](#decisions) · [Interface direction](../notch/session-island.md#interface-direction)

The visible name is Bunlet. The app uses bundle identifier `local.notchpet.dev`, the `NotchPet` executables,
the existing resource names and preference keys, and the `NotchPet` folder in Application Support.
[Naming decision](#decisions)

## Open work

- [ ] Open Settings by keyboard, move focus between pages and controls, and check dismissal.
- [ ] Check each page in Light and Dark appearances. Exercise its controls in the running app.
- Launch at login may be refused for a development build run from a temporary folder. Settings shows the reason.

## Decisions

- **Show waiting approvals on a black panel.** Settings reuses the island's approval row, whose light text measured 1.39:1
  on a white card. Black keeps one row design and its measured contrast in both appearances. Removing approvals from
  Settings was the alternative, but it would take away a place to answer them. (2027-01-02)
- **Replace activity presets with agent choices.** All former built-in presets showed the same quotas.
  Preserve the active Custom selection and order for supported agents. Ignore obsolete metrics and header preferences.
  See [Sessions](../notch/session-island.md#decisions). (2026-12-28)

- **Keep custom media local and optional.** Bunlet validates files before replacing its own copies under
  `Application Support/NotchPet/Media`. It stores one file per event or closed island state so users can move the
  originals. Missing or invalid files fall back to the built-in sounds and rabbit icons. Expanded rows keep their
  standard status icons. (2026-12-15)

- **Loop every pose in Pet settings.** Showing all seven poses together lets users compare the selected artwork
  without triggering desktop reactions. Each preview uses the pet's own timing. Playback stops when the page
  closes, the window is hidden or the Mac sleeps. Reduce Motion and Low Power Mode show still frames. (2026-12-15)

- **0016. Use Bunlet and Bunlet.app as the visible product and bundle names.** The name emphasizes the pet. Keeping
  internal identities avoids migrating existing preferences, assets and hooks. Decision 0046 allows the two library
  renames. (2026-11-06)
- **0021. Group everyday controls in Settings.** Users can change agents, display and sound in one window.
  Later decisions revised the page list. The [shortcuts](../notch/session-island.md#decisions) were removed on 2027-01-02. (2026-11-12)
- **0022. Add welcome setup and editable shortcuts.** Users can choose how approvals, visibility and quotas work.
  The [shortcuts](../notch/session-island.md#decisions) were removed on 2027-01-02.
  [0029](../sessions/integration-health.md#monitoring-controls-decisions), [0032](../notch/session-island.md#decisions) and 0037
  revise setup, listing and layout. (2026-11-16)
- **0037. Use native SwiftUI controls.** Users can adjust the island without an account or a remote service.
  The eight-page layout replaced the original nine dark pages on 2026-12-10. (2026-11-30)
- **Follow the system appearance.** Use a translucent sidebar and open agent details directly.
  Keep saved page identifiers when grouping visibility under Island & Display and sound under Alerts & Sound. (2026-12-10)
- **0046. Name the app source folder BunletApp and the two libraries AgentSetup and HookReplies.** These names identify
  their owners. A wider rename would disrupt callers for little gain. The app target, helpers, bundle ID and storage
  paths keep their existing names. (2026-12-04)
- **D7. Install and uninstall Pet, Notch and Agents from Settings.** The user initially wanted to choose which services
  run without separate downloads. Presentation switches alone would leave the work running (replaced 2026-11-12 by
  [0020](../pets/pet.md#decisions)). (2026-11-02)
