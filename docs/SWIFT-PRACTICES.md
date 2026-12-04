# Swift practices

Follow these rules when you write or review Swift code in this repository.
Each rule gives an example that follows it, or the task that will make the code follow it.
A rule marked **Not yet** describes the target. Do not copy the code that breaks it.

Sources: the [2026-10-30 review](reports/2026-10-30-session-state-and-architecture-review.md), [D3](specs/notch/session-cards.md#decisions),
and rules adapted from two MIT-licensed agent skills, [swift-architecture-skill](https://github.com/efremidze/swift-architecture-skill) and [swift-patterns-skill](https://github.com/efremidze/swift-patterns-skill).
These rules apply to the macOS 14 app and its Swift Testing suite.

## Choosing an architecture

Group related code by feature within the existing Swift targets. At startup, create shared stores and pass them to
the features that use them. Choose the pattern that fits each feature's state and effects. Record the rationale in
its spec when ownership or dependencies change. [Feature map](ARCHITECTURE.md#ownership) · [Feature folders](specs/notch/session-island.md#decisions)

- **Read-only views.** Read observable stores directly and use pure functions to format display values. See session rows
  and quota badges.
- **Screen workflows.** Use a main-actor presentation model when the screen owns confirmation, progress, cancellation
  or a result. Pass its service in during construction. `ProviderSetupController` is an example of this use of MVVM.
  [View-model decision](specs/notch/session-cards.md#decisions)
- **Rules that depend on event order.** Use a plain Swift state machine when a sequence needs deterministic tests.
  Pass in the event and any state or timing it needs. Let the controller carry out the result.
  The island timing code uses timer IDs to discard old callbacks, including when the pointer leaves and re-enters.
  [Hover timing](specs/notch/session-island.md#decisions)
- **Windows.** Give each window one AppKit controller to manage focus, monitors, timers and shutdown. Put geometry and
  target selection in functions that can run without a window. See `NotchPanelController` and `PetPanelController`.
- **Durable changes and external input.** Validate data at the adapter boundary. Let pure planners decide changes from
  supplied inputs. Keep the lock, write order and recovery in the service that performs the transaction.
  Agent setup uses this separation, and EventBridge validates incoming hook messages before the session store applies them.

In review, identify who owns the state, whether its rules can be tested without launching the app, and who stops
the work it starts.

## Structure

- Review a Swift file above 250 lines for a natural split. CI enforces a 300-line limit, with shrinking ceilings for
  existing oversized files. A folder with more than 10 direct Swift files triggers a review warning.
  [Size policy](specs/automation/ci.md#decisions)
- Stores own shared state. Mark them `@MainActor` and publish `Equatable`, `Sendable` value snapshots.
  Example: `SessionStore` publishes `SessionSnapshot`.
- Put domain rules in pure functions or static enums, with no AppKit and no I/O, so tests can reach them.
  Example: `NotchPresentation`, `IslandGeometry`, `PetPlaybackPolicy`.
- Give each module one concern.
  Example: `SessionState` owns sessions, `Usage` owns allowance data, and `AgentSetup` owns health evidence and probes.
- Write each rule once.
  Example: `AgentPathLocator` implements executable search once, with explicit health/usage policies preserving the existing caller rules.
  Other copies are listed in review L1.
- Keep verification instrumentation in one type with one entry point.
  **Not yet:** it is spread over `ServiceStartLedger`, `PetPanelController`, and `PetAppController`. R5 collects it.
- Add no package dependency without a recorded decision. [Decision 0028](specs/settings/software-updates.md#decisions) enables Sparkle in updater packages.

## State and observation

- Use `@Observable` for stores and controllers ([D4](specs/notch/desktop-recovery.md#decisions)).
  Example: `SessionStore`, `AgentUsageController`.
- Observe a store from a controller with `ObservationLoop`, not a hand-written `withObservationTracking` call ([D5](specs/usage/codex-allowance.md#decisions)).
  Example: `AgentUsageController.start()`.
- Mark `@State` as `private`. Never declare a value passed in by the parent as `@State`, because `@State` keeps only the first value.
- Keep one source of truth. Compute derived values instead of storing a copy that must be kept in step.

## Views

- Keep `body` free of side effects. Start async work that belongs to a view's lifetime with `.task(id:)`, which cancels and restarts it when the id changes.
  Example: `PetView` drives playback with `.task(id:)`.
- Give `ForEach` a stable identity from the data. Never use indices for data that can change.

## Concurrency

- Change interface state only on the main actor.
- Keep one task handle for each repeatable action. Cancel the old task before you start a new one, and capture `self` weakly.
  Example: `AgentUsageController.start()`.
- Treat `CancellationError` as a normal exit, not a failure. Do not show it to the user.
- When an owner stops, cancel its tasks and drop its queued work.
  **Not yet:** after `AgentServices.stop()`, a batch already queued in the inbox can still reach the store (review L2).

## Input and errors

- Bound every external input with a named constant.
- Report failures as small enums. Never include raw content, such as configuration, commands, or event text, in messages, logs, or diagnostics.
- Keep agent and hook identity typed. Decode wire strings once, at the boundary.
  Example: `EventBridge.Agent` and `HookEvent` type validated envelopes. `SessionKey` retains the agent enum.
  Usage transport keeps its provider string and validates it through `Agent` without changing rejection behavior.

## Code style

- Use no force unwraps outside tests. Use `guard let` and return a bounded result instead.
  **Not yet:** three remain, in `EventBridgeServer`, `SocketSupport`, and `CodexUsageConnection`.
  R3 removes both envelope unwraps. `SessionStore` already guards its tool name. Remove others when you next change their code.
- Write one statement per line.
  **Not yet:** see review L5 for the known exceptions.
- Comment the reason for a rule, not what the code does.
- Use toolchain swift-format and selected SwiftLint rules under [0015](specs/automation/ci.md#decisions).
  **Not yet:** neither tool is configured. automation/quality-gates owns rule review and a separate formatting migration.
  Keep existing code style until that task is approved. CI checks must not change source files.

## Tests

- Use Swift Testing, not XCTest. Use parameterized tests for per-agent cases.
  Example: `CodexEventAdapterTests`, `SessionStoreTests`.
- Use fictional data only. Never use real sessions, configuration, or credentials.
- For each repeatable async action, test success, failure, and cancellation or a stale result.

## Not used now

- No architecture framework such as TCA. It would add the package's first dependency for little gain at this size.
