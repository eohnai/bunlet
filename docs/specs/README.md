# Bunlet specs

Find the feature below. Its spec describes current behavior and explains decisions.
Check **Open work** for remaining tasks. If the code and spec disagree, check the code.

See the [documentation rules](../../AGENTS.md#documentation) for what to update.
The [architecture guide](../ARCHITECTURE.md) maps features to modules.
The [contributor guide](../../CONTRIBUTING.md) explains how to build Bunlet.

[Current work](../STATUS.md) · [Implementation](../implementation/README.md) · [Verification](../verification/README.md) · [Proposed features](../ROADMAP.md)

Keep each checkbox in its feature spec under **Open work**. When a spec has both kinds of work, use separate
**Implementation** and **Verification** headings. Link each section from the corresponding table.
Keep a change and its own tests together under Implementation. Put independent checks under Verification.

## Sessions

- [Event bridge](sessions/observation-bridge.md) lists the hook fields the helper sends over the local socket.
- [Session state](sessions/session-state.md) describes how accepted events change a session's status.
- [Integration health](sessions/integration-health.md) explains what each connection check measures.
- [Codex setup](sessions/codex-setup.md) covers hook installation, repair and removal.
- [Grok Build and Cursor](sessions/observation-bridge.md#cursor-cli) covers setup and the events Bunlet observes.
- [Claude Code setup](sessions/claude-setup.md) also covers removing the status-line wrapper of earlier versions.
- [Monitoring controls](sessions/integration-health.md#monitoring-controls) describes what happens when you pause or resume an agent.
- [Pane navigation](sessions/pane-navigation.md) explains how Bunlet finds the terminal pane or app for a session.
- [Desktop coding sessions](sessions/pane-navigation.md#desktop-coding-sessions) covers setup and return navigation for ChatGPT and Claude Desktop.
- [Antigravity setup](sessions/antigravity-setup.md) covers `~/.gemini/config/hooks.json` setup, observation and return navigation for Antigravity App, IDE and CLI.
- [OpenCode setup](sessions/opencode-setup.md) covers the owned `~/.config/opencode/plugins/bunlet.js` plugin and what it observes.

## Notch

- [Session island](notch/session-island.md) covers opening and hiding the island, project grouping and shortcut targets.
- [Notifications](notch/attention.md) covers snoozing, alert rules and system Focus.
- [Builds and reviews](notch/developer-status.md) describes developer status in Statistics.
- [Session rows](notch/session-cards.md) describes agent badges and host details, prompt timers, previews and requests inside the row.
- [Quota badges](notch/allowance-strip.md) covers the displayed limit, the last successful reading and elapsed-time markers.
- [Desktop behavior and focus](notch/desktop-recovery.md) covers displays, Spaces, fullscreen and sleep.
- [Resource efficiency](notch/resource-efficiency.md) lists proposed idle budgets for the M2 MacBook Air. Measurements are pending.

### Island pages

1. [Island pages](notch/island-pages.md) covers navigation and live System readings.
2. [Tokens](notch/token-page.md) shows opt-in counts by agent and model.
3. [System graphs](notch/system-graphs.md) shows the last minute of activity and the Mac thermal state.
4. [Keep Awake](notch/keep-awake.md) prevents idle sleep for a set time or until stopped.

## Usage

Bunlet reads local transcripts only when token counting is on. It never reads credentials.
See the [token counting policy](telemetry/statistics.md#decisions).

- [Codex allowance](usage/codex-allowance.md) covers the startup check and live Codex App Server notifications.
- [Antigravity allowance](usage/antigravity-allowance.md) covers signed-in CLI quota windows.
- [Claude allowance](usage/claude-allowance.md) describes how Bunlet asks Claude Code for the account's limits, and when.
- [Token statistics](telemetry/statistics.md) covers local Claude Code and Codex usage, model totals, recent speed and Mac activity.
- [Local skill history](../ROADMAP.md#local-skill-history) records the accepted direction for an optional collector.

## Actions

- [Local responses](actions/local-responses.md) covers one-time approvals, native questions, the optional Bunlet question tool and handoff.
- [Replies while the screen is locked](../ROADMAP.md#replies-while-locked) is an open proposal.

## Pet

- [Pet behavior](pets/pet.md) covers docking, dragging and reactions to session events.
- [Custom artwork](pets/custom-artwork.md) describes the PNG, sprite sheet and pet pack formats and how Bunlet imports them.

## App

- [Settings](settings/settings.md) lists the controls on each page and how Bunlet saves preferences.
- [Software updates](settings/software-updates.md) covers packaging a release and updating through Sparkle.
- [Continuous integration](automation/ci.md) describes the GitHub Actions checks for pull requests and pushes to `main`.
- [App verification](automation/app-verification.md) drives an isolated copy of Bunlet through the island.

## Contracts and interface rules

- [Agent events v1](../contracts/agent-events-v1.md) defines the messages the hook helper sends to the app.
- [Codex hook setup](../contracts/provider-setup.md#codex-lifecycle-hooks) and [provider setup](../contracts/provider-setup.md) define which configuration entries Bunlet can change or remove.
- [Local actions v1](../contracts/local-actions-v1.md) defines how Bunlet matches replies to requests and handles delivery failures.
- [Quota intake](notch/allowance-strip.md#quota-readings) defines the quota sources and how long their readings last.
- [Pet workflows](../contracts/pet-workflows.md) specifies artwork limits and what happens when an import fails.
- [Interface direction](notch/session-island.md#interface-direction) covers layout, motion and accessibility.
