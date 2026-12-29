# Verification

Use this table to find checks on a running build, tests of specific behavior and performance measurements.
Follow the link to record each result in the feature spec. An open check alone says nothing about how much code exists.

[Implementation](../implementation/README.md) · [Current work and blockers](../STATUS.md) · [All specs](../specs/README.md)

## Sessions and replies

| Feature | What to check |
| --- | --- |
| [Local responses](../specs/actions/local-responses.md#verification) | Approvals, questions, cancellation and handoff with real clients |
| [OpenCode](../specs/sessions/opencode-setup.md#verification) | Return to the originating terminal |
| [Claude Code](../specs/sessions/claude-setup.md#open-work) | Repeat setup, recovery, trust and removal |
| [Codex](../specs/sessions/codex-setup.md#open-work) | Launcher migration, hook review, conflicts and removal |
| [Antigravity](../specs/sessions/antigravity-setup.md#open-work) | Connect, preview, timer, return and removal |
| [Event bridge](../specs/sessions/observation-bridge.md#open-work) | Event delivery without Otty and terminal-launched Cursor |
| [Session state](../specs/sessions/session-state.md#open-work) | Resume work after an interruption |
| [Integration health](../specs/sessions/integration-health.md#open-work) | Receiver status, delivery time and timeouts |
| [Monitoring controls](../specs/sessions/integration-health.md#monitoring-controls-open-work) | Pause, resume, cancellation and disconnect |
| [Pane navigation](../specs/sessions/pane-navigation.md#open-work) | Terminal focus, fallback and timeouts |
| [Desktop sessions](../specs/sessions/pane-navigation.md#desktop-coding-sessions-open-work) | Alerts and return to the correct app or thread |

## Island and pet

| Feature | What to check |
| --- | --- |
| [Session island](../specs/notch/session-island.md#open-work) | Opening, dismissal, hit testing and sizing |
| [Session rows](../specs/notch/session-cards.md#open-work) | Session identity, timers, approvals and failure cues |
| [Notifications](../specs/notch/attention.md#open-work) | Snooze and Focus |
| [Quota badges](../specs/notch/allowance-strip.md#open-work) | Narrow layouts, cached values and resets |
| [Desktop behavior](../specs/notch/desktop-recovery.md#open-work) | Displays, Spaces, keyboard focus, sleep and wake |
| [Builds and reviews](../specs/notch/developer-status.md#open-work) | Overlapping build results |
| [Resource efficiency](../specs/notch/resource-efficiency.md#verification) | Idle use, animation and memory growth |
| [Pet](../specs/pets/pet.md#open-work) | Docking, placement, reactions and resource use |
| [Custom artwork](../specs/pets/custom-artwork.md#open-work) | Import, rejection and cancellation |

## Usage and settings

| Feature | What to check |
| --- | --- |
| [Token statistics](../specs/telemetry/statistics.md#open-work) | Opt-in counts and island updates |
| [Antigravity allowance](../specs/usage/antigravity-allowance.md#open-work) | Both quota pools, reset and missing CLI |
| [Claude allowance](../specs/usage/claude-allowance.md#open-work) | Older versions, plan types and signed-out behavior |
| [Codex allowance](../specs/usage/codex-allowance.md#open-work) | Account switches and live changes |
| [Settings](../specs/settings/settings.md#open-work) | Keyboard navigation, appearance and dismissal |
| [Software updates](../specs/settings/software-updates.md#open-work) | Live update after the first public release |

## Island pages

These checks need a build with the corresponding [feature](../implementation/README.md#island-pages).

| Feature | What to check |
| --- | --- |
| [Island pages](../specs/notch/island-pages.md#verification) | Page order, interruption, focus and reduced motion |
| [System graphs](../specs/notch/system-graphs.md#verification) | Sample gaps, sleep and idle overhead |
| [Tokens](../specs/notch/token-page.md#verification) | Period totals and narrow layouts |
| [Keep Awake](../specs/notch/keep-awake.md#verification) | Keyboard editing, menu Stop, wake and quit |
