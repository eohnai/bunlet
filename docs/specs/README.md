# Bunlet specs

Use this index to find the behavior, decisions and open work for the feature you're changing. Specs describe
current behavior and label work that has yet to ship. When code and prose disagree, check the code. For earlier
designs, see Git history. [Documentation policy](automation/project-records.md#decisions)

The [roadmap](../ROADMAP.md) groups proposed follow-ups by priority and links to the reference apps that inspired them.

Feature specs use checked tasks for delivered work. Unchecked tasks under **Open work** cover remaining implementation and verification.

For build instructions, see the [contributor guide](../../CONTRIBUTING.md). The [project status](../STATUS.md) lists
current work and next steps. Known problems are under **Open work** in each spec. The [architecture guide](../ARCHITECTURE.md) maps features to modules.

Bunlet reads local transcripts only while token counting is on. It changes agent configuration through its own
reversible entries and never reads credentials. [Token counting policy](telemetry/statistics.md#decisions)

## Sessions

- [Event bridge](sessions/observation-bridge.md) lists the hook fields the helper sends over the local socket.
- [Session state](sessions/session-state.md) describes how accepted events change a session's status.
- [Integration health](sessions/integration-health.md) explains what each connection check measures.
- [Codex setup](sessions/codex-setup.md) covers hook installation, repair and removal.
- [Claude Code setup](sessions/claude-setup.md) also covers removing the status-line wrapper of earlier versions.
- [Monitoring controls](sessions/monitoring-controls.md) describes what happens when you pause or resume an agent.
- [Pane navigation](sessions/pane-navigation.md) explains how Bunlet finds the terminal pane or app for a session.
- [Desktop coding sessions](sessions/desktop-coding-sessions.md) covers setup and return navigation for ChatGPT and Claude Desktop.
- [Antigravity setup](sessions/antigravity-setup.md) covers `~/.gemini/config/hooks.json` setup, observation and return navigation for Antigravity App, IDE and CLI.
- [OpenCode setup](sessions/opencode-setup.md) covers the owned `~/.config/opencode/plugins/bunlet.js` plugin and what it observes.

## Notch

- [Session island](notch/session-island.md) covers opening and hiding the island, project grouping and shortcut targets.
- [Notifications](notch/attention.md) covers snoozing, alert rules and system Focus.
- [Builds and reviews](notch/developer-status.md) describes developer status in Statistics.
- [Session rows](notch/session-cards.md) describes agent badges and host details, prompt timers, previews and request cards.
- [Quota badges](notch/allowance-strip.md) covers the displayed limit, the last successful reading and elapsed-time markers.
- [Desktop behavior and focus](notch/desktop-recovery.md) covers displays, Spaces, fullscreen and sleep.
- [Resource efficiency](notch/resource-efficiency.md) lists proposed idle budgets for the M2 MacBook Air. Measurements are pending.

## Usage

- [Codex allowance](usage/codex-allowance.md) covers the startup check and live Codex App Server notifications.
- [Antigravity allowance](usage/antigravity-allowance.md) covers signed-in CLI quota windows.
- [Claude allowance](usage/claude-allowance.md) describes how Bunlet asks Claude Code for the account's limits, and when.
- [Token statistics](telemetry/statistics.md) covers local Claude Code and Codex usage, model totals, recent speed and Mac activity.
- [Local skill history](telemetry/skill-history.md) records the accepted direction for an optional collector.

## Actions

- [Local responses](actions/local-responses.md) describes which agents support approvals, questions and follow-ups, and when a reply must go through the terminal.
- [Replies while the screen is locked](actions/locked-screen-replies.md) is an open proposal.

## Pet

- [Pet behavior](pets/pet.md) covers docking, dragging and reactions to session events.
- [Custom artwork](pets/custom-artwork.md) describes the PNG, sprite sheet and pet pack formats and how Bunlet imports them.

## App

- [Settings](settings/settings.md) lists the controls on each page and how Bunlet saves preferences.
- [Software updates](settings/software-updates.md) covers packaging a release and updating through Sparkle.
- [Continuous integration](automation/ci.md) describes the GitHub Actions checks for pull requests and pushes to `main`.
- [Project records](automation/project-records.md) describes where to find and record decisions.

## Contracts and notes

- [Agent events v1](../contracts/agent-events-v1.md) defines the messages the hook helper sends to the app.
- [Codex hook setup](../contracts/codex-hook-setup.md) and [provider setup](../contracts/provider-setup.md) define which configuration entries Bunlet can change or remove.
- [Local actions v1](../contracts/local-actions-v1.md) defines how Bunlet matches replies to requests and handles delivery failures.
- [Quota intake](../contracts/usage-intake.md) defines the quota sources and how long their readings last.
- [Pet workflows](../contracts/pet-workflows.md) specifies artwork limits and what happens when an import fails.
- [Reference adoption](../notes/reference-adoption.md) records which behaviors Bunlet adopted. [Reference UI](../notes/reference-ui.md) records layout measurements and interactions.
