# Architecture

The GitHub helper selects workflow results by run number and attempt.

Bunlet is one Swift package with a SwiftUI and AppKit app and three small helper executables. It needs macOS 14 on
Apple silicon. The only package dependency is Sparkle, linked only in update-enabled builds
([0028](specs/settings/software-updates.md#decisions)). Coding rules are in [SWIFT-PRACTICES.md](SWIFT-PRACTICES.md),
and feature behavior is in the [specs](specs/README.md).

Grok Build uses the existing Cursor identity and accepts desktop and terminal event shapes. OpenCode pairs pending forms and permissions by session and request ID. OpenCode and Antigravity route child events to the parent’s subagent counter. Observation adapters discard error details and never send decisions.

## Processes

| Executable | Runs when | Does |
| --- | --- | --- |
| `NotchPet` (Bunlet.app) | The user opens Bunlet | Receives events and quota, holds all state, shows the island, pet and Settings |
| `NotchPetHook` | An agent fires a lifecycle hook | Sends one bounded event to the app, then exits silently |
| `NotchPetStatusLine` | Claude Code refreshes a status line that an earlier Bunlet wrapped | Runs the user's original status line |
| `NotchPetActionHook` | A hook or the OpenCode plugin offers a request | Holds the request open and returns the user's one explicit answer |

The helpers live inside the app bundle. Agent hooks run launchers in `~/Library/Application Support/NotchPet/Launchers/`
instead, and each launch of Bunlet points the launchers at its own helpers. Hook entries therefore stay the same when
Bunlet updates, moves, or another copy starts ([0043](specs/sessions/codex-setup.md#decisions)). The old status-line wrapper still names the helper inside the
app.

## Names

The app is called Bunlet, and its source folder is `Sources/BunletApp/`. These parts keep the older name NotchPet:

| Name | Why it stays |
| --- | --- |
| `NotchPet` Swift target and app executable | Packaging and the app's resource bundles use it |
| `NotchPetHook`, `NotchPetActionHook` and `NotchPetStatusLine` helpers | Installed hooks and old status lines can name them |
| `~/Library/Application Support/NotchPet/` | It holds imported pets, token totals, setup records and hook launchers |
| Bundle identifier `local.notchpet.dev` | Preferences are saved under it |
| `notch-pet` in the socket folder and build folder | The app and its helper must agree on the socket path |

Renaming one can break packaging, installed hooks or saved data, so it needs a decision first.
([0016 and 0046](specs/settings/settings.md#decisions))

## Targets

| Target | Owns | Depends on |
| --- | --- | --- |
| `EventBridge` | Agent and hook identities, the version-1 envelope, per-agent adapters, terminal detection, lossless JSON scanning and the Unix socket | nothing |
| `SessionState` | `SessionStore`, its inbox, and pure presentation rules: ordering, listing, geometry and alerts | `EventBridge` |
| `Usage` | `UsageStore`, the Codex, Claude Code and Antigravity quota readers, and the transcript watcher, reader and `TranscriptTokenCounter` | `EventBridge` |
| `AgentSetup` | Health probes, agent path lookup, setup planners, owned transactions and recovery | `EventBridge` |
| `HookReplies` | Action requests and replies, per-agent reply formats and the interactive transport | `EventBridge`, `SessionState` |
| `Pet` | Artwork, packs, imports, preferences, placement and playback rules | nothing |
| `NotchPet` | App composition, windows, Settings, the menu and app-owned services | all of the above |

`PetArtwork` reads the built-in White Holland Lop's name, frames and timing from the bundled manifest.
The built-in pet needs no import or saved pack. [Default pet decision](specs/pets/pet.md#decisions)
The [Settings gallery](specs/settings/settings.md#decisions) reads the current library selection and uses
`PetView` for each pose. `PetWindowPlayback` supplies window visibility and sleep state.

`Pet` imports no session or event types. The app translates session snapshots into pet moods.
`PetSurfaceView` owns the interruptible rest timer. `CompanionMedia` stores imported sounds and closed-state
icons under `NotchPet/Media` in Application Support. `SessionRecord` keeps the latest eight distinct activity
changes and an optional Claude context reading in memory.
The app prepares prompt text for the user's image generator. The [offline importer](specs/pets/custom-artwork.md#decisions)
checks generated sheets against the requested grid and margins before installing them through the usual pack library.

The `NotchPet` target takes its sources from `Sources/BunletApp/`. The app entry point and shared wiring sit at
the target root. `Island/`, `DesktopPet/` and `Terminal/` hold their feature code. `Settings/Connections/` holds
provider setup screens and controls. `Agents/` holds app-side services for usage, local responses and token counts.

## Ownership

Bunlet groups app code by feature. The feature's state and effects determine its architecture. SwiftUI can read
shared stores directly. A workflow that owns progress, drafts or cancellation can use a presentation model.
An event sequence that needs deterministic tests can use a plain Swift state machine.
[View-model decision](specs/notch/session-cards.md#decisions) · [Swift practices](SWIFT-PRACTICES.md#choosing-an-architecture)

| Feature | Architecture and state owner | Effects and lifecycle |
| --- | --- | --- |
| [Island](specs/notch/session-island.md#decisions) | A Swift state machine (`IslandTiming`) decides how alert and pointer timers open and close the panel. `NotchWindowState` tracks expansion, live pull-down drag, dock highlight, selection and collapsed projects. `NotchDisplayLookup` resolves screens and cutouts. `BunletSettingsTypes` holds the island and display value types. | One `NotchPanelController` reads the pointer and editing state, runs timers and manages the panel, hit testing, focus, shortcuts and teardown. `QuietSessionScheduler` sleeps until the next quiet-session expiry and refreshes `BunletSettings` without polling. |
| [Desktop pet](specs/pets/pet.md#decisions) | Native window controller with observable surface state (`PetSurfaceView` / `PetSurfaceState`). `Pet` owns artwork, placement and playback rules. Dragging and Settings share the docking state. | `PetPanelController` owns the window and drag lifecycle. `PetSessionAdapter` translates session updates into pet reactions. |
| [Settings](specs/settings/settings.md#decisions) | Direct SwiftUI bindings to `BunletSettings` for ordinary controls. `ProviderMonitoringModel` saves each agent's monitoring choice. The Agents page owns its selection. | `PetSettingsController` hosts the window. Views delegate setup work to the provider controller. |
| [Provider setup](specs/sessions/codex-setup.md#decisions) | A presentation model with a transactional service. `ProviderSetupController` owns confirmation, progress, cancellation and results. Planners in `AgentSetup` decide edits from configuration and ownership records. | `ProviderSetupService` runs the operation. The transaction holds the writer lock, writes changes and journal entries, and recovers interrupted writes. |
| [Connection health](specs/sessions/integration-health.md#decisions) | `ConnectionStatus` combines setup, policy and trust with live receiver and delivery evidence. Missing runtimes are neutral. Only Codex reports per-hook trust. | Each setup controller owns a cancellable metadata watch. The watch checks cancellation again on the main actor. `PetAppController` observes status changes through `ConnectionWarnings` and stops it with monitoring. |
| [Hook intake](specs/sessions/observation-bridge.md#decisions) | An adapter boundary. `EventBridge` validates and normalizes hook messages before delivery. | `AgentServices` owns the receiver and inbox. A generation identifies each start so queued callbacks from older runs can be dropped. The receiver sleeps on its socket and a stop pipe, and reports a failed socket to integration health. |
| [Sessions](specs/sessions/session-state.md#decisions) | A shared observable store. `SessionStore` owns ordering and lifecycle transitions and publishes one snapshot after applying a batch. The island and pet read that state. | `AgentServices` owns the sleep, wake and clock observers. |
| [Approvals and questions](specs/actions/local-responses.md#decisions) | The question row centers its icon across the card while keeping the answer action outside the header gesture. The action controller schedules one five-minute reminder alongside expiry. The island applies alert policy without requesting focus. The helper, transport and store bound questions to 30 minutes and approvals to one minute. A shared request store. `ActionStore` owns phases, answers and the choice sent. The main-actor `QuestionViewModel` owns paging for one request ID. The island and Settings read the same request state. | `LocalActionController` owns reply channels and checks current session evidence on each click. `HookReplies` defines transport and per-agent formats. |
| [Quota](specs/usage/codex-allowance.md#decisions) | A shared observation store. `UsageStore` owns quota readings, which views format for display. | `AgentUsageController` starts and stops provider polling. |
| [Token statistics](specs/telemetry/statistics.md#decisions) | An opt-in counting service. `TokenStatistics` owns the preference, and `TranscriptTokenCounter` serializes transcript processing. | Transcript watches and reads run while counting is enabled. |
| [Terminal navigation](specs/sessions/pane-navigation.md#decisions) | Explicit target policy and terminal adapters. `TerminalNavigation` owns links and navigation in progress. `TerminalPolicy` chooses addressable targets. | Terminal adapters and `TerminalTargets` focus an app or pane. Bunlet never types into one. |

`PetAppController` creates the shared stores and app services at launch. `FeatureSettingsModel` starts every runtime
and reports startup failures so Settings can offer a retry. Controllers observe stores through `ObservationLoop`.
[Runtime ownership](specs/pets/pet.md#decisions) · [Observation](specs/usage/codex-allowance.md#decisions)

`IslandSessionList` arranges the listed sessions by project, by agent or as a flat list for the open island. The view
and keyboard actions share its row order. The island passes the section identity to the row builder so project groups can omit the duplicate folder. The island and monitor share `NotchSessionCard`, which shows
the host in details and keeps the terminal metadata available for navigation. `SessionRowActions` splits each row's
pending requests into inline approvals, verified island questions and terminal fallbacks. `NotchWindowState.destination` selects the session list or a question. One persistent container measures both pages at the same width and clips them to the island outline. The panel delegate reports key-window changes to the editor. Number hints and shortcuts share that focus state. The editor keeps its last page read-only during delivery and replaces its footer controls with status. A cancellable SwiftUI task returns to sessions one second after the helper acknowledges the answer, only for the active request. `BunletSettings` stores the layout preference. The switch-session shortcut
follows whether the open island has at least two visible sessions.

`SessionPins` holds the in-memory keys shared by the island and the movable pet session panel. Session snapshots
carry bounded recent activity and optional reported context. Visible rows use a cancellable `SessionWorkspace`
lookup. Approval previews format the supplied input without reading project files.
`SessionAlerts` applies quiet rules to sounds and panel expansion. [Notifications](specs/notch/attention.md)
describes Focus authorization. Connection warnings reuse the session inactivity check and FocusSharing policy. The Sessions quota row reads the usage store, including existing signed-in
[Antigravity CLI](specs/usage/antigravity-allowance.md) readings. The session card leaves tool transitions to
the history view. Statistics reads retained daily totals and offers user-triggered public service checks.
[Developer status](specs/notch/developer-status.md) observes local file replacements while visible.
The separate command-line publishers run only when invoked by the user.

The island window is 760 points wide, or wider when **Maximum panel width** needs more room. The closed shape uses
the same dimensions for drawing and hit testing. **Notch width** adjusts it and is 0 by default. `IslandVisibility`
decides whether a closed island shows, waits for the pointer to reveal it, or stays hidden. Hiding uses the full list
returned by `BunletSettings.visibleSessions`. The open island keeps collapsed group IDs and selection in
`NotchWindowState`. Its row actions use the visible rows of `IslandSessionList`. For **Auto-hide at idle**,
`NotchPanelController` measures quiet time from `SessionStore.lastEventReceiptNs`, the receipt time of the last
accepted event ([0037](specs/settings/settings.md#decisions)).

## Data flow

**Events.** An agent hook, or for OpenCode Bunlet's plugin, runs `NotchPetHook`, whose adapter keeps only the fields the
[contract](contracts/agent-events-v1.md) allows, plus short prompt and reply previews. For Antigravity, the helper also
writes `{}` to stdout to satisfy Antigravity's protojson contract without altering tool decisions. It writes one frame to
`/private/tmp/notch-pet-<uid>/events-v1.sock`. The app validates the frame, drops it if that agent is paused, queues it
in `SessionEventInbox` and applies it once to `SessionStore` on the main actor. `SessionEnd` advances the capture-time
watermark, and a later start or prompt passes the ordering and turn checks before it can resume that session ID
([0035](specs/sessions/session-state.md#decisions)). The island, pet and sounds react to the new snapshot.

**Quota.** `AgentUsageController` starts one read per enabled quota provider at launch.
Sessions share one task per provider. [Codex](specs/usage/codex-allowance.md) uses a bounded App Server connection.
Quota and account notifications trigger a full read. [Claude Code](specs/usage/claude-allowance.md) uses `get_usage`.
[Antigravity](specs/usage/antigravity-allowance.md) uses `agy usage --json`.
`UsageProcess` limits time and output. `UsageStore` keeps the latest reading in memory under the
[quota cache rules](specs/notch/allowance-strip.md#last-reading). Quota bars show usage and elapsed time.

`ProviderLogo` caches the five agents’ SVGs for the island, monitor and Settings. OpenCode uses a separate light variant.

**Tokens.** `TokenStatistics` owns the switch in Settings → Statistics. While it is on, `TranscriptWatcher` reports
changed session files, and `TranscriptTokenCounter` reads only what was added to them, off the main actor. The command loop orders switches and saves.
Pausing cancels the current counting interval. Queued reads check that interval before opening a file and accepting each line.
The counter persists a pause flag separately from totals and resumes at the time of the switch.
Startup and calendar day changes expire old history through the same command loop, even while paused
([Token counting decisions](specs/telemetry/statistics.md#decisions)).

**[Activity](specs/telemetry/statistics.md#decisions).** The same counter assigns response growth to validated models
and holds recent output buckets in memory. The Codex file position preserves turn context between incremental reads.
`TokenStatistics` derives period totals and optional estimates. `BunletSettings` holds the [quota row](specs/notch/session-island.md#decisions)
preferences and one `MacMetricsMonitor`. `IslandActivityOptions` saves agent selection, order, visibility and pace. `PetAppController` starts the monitor at launch and stops it on quit.
It runs a two-second `MacMetricsSampler` loop for Mach counters and optional GPU utilization from IOKit.
Sleep cancels the loop and clears the last minute of in-memory samples. Wake starts it again. Output speed uses the token counter independently.

**Replies.** `NotchPetActionHook` streams a held request to the app over its own socket
([local actions](contracts/local-actions-v1.md)). `LocalActionController` shows a native request, rechecks it against
`SessionStore` on Send, and writes one reply back. The OpenCode plugin generated by `AgentSetup`
checks the live request again before submitting an approval or form answer. The plugin owns the form keys
and option values. The shared question editor keeps selections separate from custom text. `HookReplies` gates the plugin handshake on
[monitoring and response consent](specs/actions/local-responses.md#decisions).
For Codex, Grok Build and Antigravity, `QuestionToolServer` in `HookReplies` serves `ask_user` over stdio.
Each call owns one private socket and request UUID. The island lists these questions separately without adding sessions.
Settings copies the launcher configuration for the user to merge.

**Navigation.** Clicking a session uses the terminal identity the hook reported. `TerminalTargets` focuses the exact
pane or activates the app. Navigation never affects monitoring.

## Storage

| Data | Where | Why |
| --- | --- | --- |
| Sessions, requests, quota readings | Memory | They describe live processes. A restart needs fresh evidence. |
| Preferences, monitoring choices, pet size and placement | `UserDefaults` | Small values |
| Daily token totals by agent and model (90 days) and pause flag. While counting is on, model context, read positions and hashed response IDs | `~/Library/Application Support/NotchPet/Statistics/` | Too large for preferences |
| Imported pets | `~/Library/Application Support/NotchPet/Pets/` | Validated data files |
| Hook ownership records and journals | `~/Library/Application Support/NotchPet/Integrations/<agent>/` | Lets Bunlet remove only what it added |
| Hook launchers | `~/Library/Application Support/NotchPet/Launchers/` | Rewritten at each launch to run that copy's helpers |
| Credentials | The agents' own storage | Bunlet never reads or copies them |

There is no database ([0003](specs/sessions/session-state.md#decisions)). Runtime files, imported packs and
captured session data stay outside the repository.

## Launch environment

`AppEnvironment` holds the preferences, storage folder, socket and agent access for one launch. A normal launch uses the
person's own. In debug builds, `Verification/` supplies a temporary set and accepts test commands
([app verification](specs/automation/app-verification.md#isolation)).

## Island pages

`ActionNotchPanel` forwards trackpad events to `NotchWindowState`, which owns [page selection](specs/notch/island-pages.md#decisions).
`IslandSwipe` resolves direction and release speed. `PageSpring` drives the page offset and underline.
`IslandPages` keeps every page mounted at `NotchWindowState.pageHeight`. `IslandScroll` fades a page that continues below.
[Tokens](specs/notch/token-page.md#decisions) reads the shared counter. The [System page](specs/notch/system-graphs.md#decisions) plots timestamped samples from the shared Mac monitor.
The menu and island share a [Keep Awake controller](specs/notch/keep-awake.md#decisions) through the app’s `BunletSettings`.
`KeepAwakeController` owns the deadline and the wake and clock observers. `IdleSleepRequest` creates and releases IOKit assertions.
`PetAppController` stops the run on quit. Bunlet stores no run or display preference on disk.

## Open spikes

- **Temperatures, two hours.** Can an unprivileged app identify separate CPU and GPU readings on the M2 Air?
  Check units, sensor identity, missing values and sampling cost. Record evidence by chip in [System graphs](specs/notch/system-graphs.md#decisions).
- **Closed lid, two hours.** Compare [Apple's external display setup](https://support.apple.com/en-us/102282) with standalone operation.
  Check permissions, battery use, crash recovery and how to preserve another app's settings.
  Use documentation and source review only. Record limits in [Keep Awake](specs/notch/keep-awake.md#decisions) before proposing any system change.

## Decisions

Each [feature spec](specs/README.md) records the choices that led to its design. See the
[documentation policy](../AGENTS.md#documentation) for how to record a new choice.
