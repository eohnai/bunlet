# Architecture

Bunlet is one Swift package with a SwiftUI and AppKit app and three small helper executables. It needs macOS 14 on
Apple silicon. The only package dependency is Sparkle, linked only in update-enabled builds
([0028](decisions/0028-use-sparkle-for-app-updates.md)). Coding rules are in [SWIFT-PRACTICES.md](SWIFT-PRACTICES.md),
and feature behavior is in the [specs](specs/README.md).

## Processes

| Executable | Runs when | Does |
| --- | --- | --- |
| `NotchPet` (Bunlet.app) | The user opens Bunlet | Receives events and quota, holds all state, shows the island, pet and Settings |
| `NotchPetHook` | An agent fires a lifecycle hook | Sends one bounded event to the app, then exits silently |
| `NotchPetStatusLine` | Claude Code refreshes a status line that an earlier Bunlet wrapped | Runs the user's original status line |
| `NotchPetActionHook` | An agent fires a hook that waits for a reply | Holds the request open and returns the user's one explicit answer |

The helpers live inside the app bundle. Agent hooks run launchers in `~/Library/Application Support/NotchPet/Launchers/`
instead, and each launch of Bunlet points the launchers at its own helpers. Hook entries therefore stay the same when
Bunlet updates, moves, or another copy starts ([0043](decisions/0043-run-hooks-through-fixed-launchers.md)). The old status-line wrapper still names the helper inside the
app.

## Targets

| Target | Owns | Depends on |
| --- | --- | --- |
| `EventBridge` | Agent and hook identities, the version-1 envelope, per-agent adapters, terminal detection, lossless JSON scanning and the Unix socket | nothing |
| `SessionState` | `SessionStore`, its inbox, and pure presentation rules: ordering, listing, geometry and alerts | `EventBridge` |
| `Usage` | `UsageStore`, the Codex and Claude Code quota readers, and the transcript watcher, reader and `TranscriptTokenCounter` | `EventBridge` |
| `AgentSetup` | Health probes, agent path lookup, setup planners, owned transactions and recovery | `EventBridge` |
| `HookReplies` | Action requests and replies, per-agent reply formats and the interactive transport | `EventBridge`, `SessionState` |
| `Pet` | Artwork, packs, imports, preferences, placement and playback rules | nothing |
| `NotchPet` | App composition, windows, Settings, the menu and app-owned services | all of the above |

The two agent library names describe setup and replies through hooks. [Target names](decisions/0046-name-agent-setup-and-hook-replies.md)

`Pet` imports no session or event types. The app translates session snapshots into pet moods.

The `NotchPet` target takes its sources from `Sources/BunletApp/`. The app entry point and shared wiring sit at
the target root. `Island/`, `DesktopPet/` and `Terminal/` hold their feature code. `Settings/Connections/` holds
provider setup screens and controls. `Agents/` holds app-side services for usage, local responses and token counts.

## Ownership

`IslandHoverTiming` decides when pointer entry or departure schedules, cancels or completes an open or close.
`NotchPanelController` owns the timer task, reads the current pointer and editing state, and applies window and focus
changes. `NotchWindowState.expanded` is the single stored expansion value. [Hover timing](decisions/0044-pilot-island-hover-timing.md)

The [size policy](decisions/0045-check-swift-file-and-folder-sizes.md) applies across Swift targets.

`PetAppController` starts at launch and owns the shared `SessionStore`, `UsageStore` and `TokenStatistics`.
`FeatureSettingsModel` starts every runtime and reports any that failed so Settings can offer a retry
([0020](decisions/0020-one-app-with-pet-mode.md)). `ProviderMonitoringModel` saves one on or off choice per agent.

`AgentServices` owns the event receiver and inbox, `AgentUsageController` for quota reads,
and the sleep, wake and clock-change observers. Each start gets a new generation, and queued callbacks from an older
generation are dropped. `ProviderSetupController` runs Connect, Check, Remove and automatic setup per agent.
`LocalActionController` owns reply channels.

`NotchPanelController` owns the island window, its geometry, focus, hit testing and shortcut registration. The
switch-session shortcut follows whether the open island has at least two visible sessions. `PetPanelController` owns
the pet window. Its observable surface state also supplies the desktop-pet switch, so a drag and a Settings action read
the same docking state. `PetSettingsController` hosts the resizable Settings window. The Agents page owns the selected
connection view and delegates checks and changes to the provider controllers. Views observe stores and render their snapshots
through pure functions such as `NotchPresentation`, `NotchAllowancePresentation`, `IslandGeometry` and
`PetPresentation`. A view model exists only where a view owns state, such as drafts and pending actions
([D3](DECISIONS.md#d3-add-view-models-only-where-a-view-owns-state)). Controllers observe stores through
`ObservationLoop` ([D5](DECISIONS.md#d5-observe-stores-from-controllers-with-withobservationtracking)).

`IslandSessionList` arranges the listed sessions into project sections or a flat list for the open island. The view
and keyboard actions share its row order. `BunletSettings` stores the layout preference.

The island window is 760 points wide, or wider when **Maximum panel width** needs more room. The closed shape uses
the same dimensions for drawing and hit testing. **Notch width** adjusts it and is 0 by default. `IslandVisibility`
decides whether a closed island shows, waits for the pointer to reveal it, or stays hidden. Hiding uses the full list returned by `BunletSettings.visibleSessions`. The open island keeps collapsed project IDs and selection in `NotchWindowState`. Its row actions use the visible rows of `IslandSessionList`. For **Auto-hide at idle**,
`NotchPanelController` measures quiet time from `SessionStore.lastEventReceiptNs`, the receipt time of the last
accepted event ([0037](decisions/0037-revamp-settings-to-match-reference-0-1-49.md)).

## Data flow

**Events.** An agent hook runs `NotchPetHook`, whose adapter keeps only the fields the
[contract](contracts/agent-events-v1.md) allows, plus short prompt and reply previews. It writes one frame to
`/private/tmp/notch-pet-<uid>/events-v1.sock`. The app validates the frame, drops it if that agent is paused, queues it
in `SessionEventInbox` and applies it once to `SessionStore` on the main actor. `SessionEnd` advances the capture-time
watermark, and a later start or prompt passes the ordering and turn checks before it can resume that session ID
([0035](decisions/0035-remove-the-unknown-session-state.md)). The island, pet and sounds react to the new snapshot.

**Quota.** For Codex, `AgentUsageController` reads the App Server once when agent services start, then every 120
seconds while a Codex session is active. For Claude it starts the installed `claude` command for one `get_usage` request
at the same start, then every 5 minutes while a Claude session is active
([0041](decisions/0041-read-claude-limits-through-claude-code.md)). `UsageProcess` runs both programs within fixed
limits, and both feed `UsageStore` ([quota intake](contracts/usage-intake.md)). The badge shows the last cached reading with
windows and reports failed reads in its [hover details](specs/notch/allowance-strip.md#last-reading-and-hover-details).

**Tokens.** `TokenStatistics` owns the switch in Settings → Statistics. While it is on, `TranscriptWatcher` reports
changed session files, and `TranscriptTokenCounter` reads only what was added to them, off the main actor. One loop runs
every command in order, so switching off comes after any read that began earlier. While it is off, no session file is
opened ([0040](decisions/0040-count-tokens-from-local-transcripts.md)).

**Replies.** `NotchPetActionHook` streams a held request to the app over its own socket
([local actions](contracts/local-actions-v1.md)). `LocalActionController` shows it, rechecks it against
`SessionStore` on Send, and writes one reply back.

**Navigation.** Clicking a session uses the terminal identity the hook reported. `TerminalTargets` focuses the exact
pane or activates the app. Navigation never affects monitoring.

## Storage

| Data | Where | Why |
| --- | --- | --- |
| Sessions, requests, quota readings | Memory | They describe live processes. A restart needs fresh evidence. |
| Preferences, monitoring choices, pet size and placement | `UserDefaults` | Small values |
| Daily token totals (90 days). While counting is on, read positions and hashed response IDs | `~/Library/Application Support/NotchPet/Statistics/` | Too large for preferences |
| Imported pets | `~/Library/Application Support/NotchPet/Pets/` | Validated data files |
| Hook ownership records and journals | `~/Library/Application Support/NotchPet/Integrations/<agent>/` | Lets Bunlet remove only what it added |
| Hook launchers | `~/Library/Application Support/NotchPet/Launchers/` | Rewritten at each launch to run that copy's helpers |
| Credentials | The agents' own storage | Bunlet never reads or copies them |

There is no database ([0003](decisions/0003-store-state-without-a-database.md)). Runtime files, imported packs and
captured session data stay outside the repository.

## Decisions

Decision records are in [`decisions/`](decisions/), and the early project-wide ones (D1 to D6) are in
[DECISIONS.md](DECISIONS.md). [0033](decisions/0033-docs-describe-the-present.md) explains why the docs describe only
the present.
