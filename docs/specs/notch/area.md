# Notch

Owns the notch island window, pill and panel geometry, session list and row cards, quota badges, desktop recovery, and resource efficiency. Code: `Sources/BunletApp/Island`, `Sources/SessionState`.

## Specs
- `session-island`: pill and panel around the camera notch, project grouping, hiding rules and shortcut targets.
- `session-cards`: session rows, agent and host labels, prompt timers, previews and non-interactive request cards.
- `allowance-strip`: quota badges for Codex and Claude Code beside the notch with immediate hover details and click-to-toggle remaining vs. used.
- `desktop-recovery`: display changes, Spaces, fullscreen, sleep/wake recovery and native focus rules.
- `resource-efficiency`: idle CPU, memory and wake budgets on an M2 MacBook Air.

## Shared context
- Visual layout and sizing reference: [reference-ui](../../notes/reference-ui.md), [companion-ui-direction](../../notes/companion-ui-direction.md).
