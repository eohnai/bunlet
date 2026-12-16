# Status

## Now

PRs #83–#86 are merged into main at `39bf3fe`, covering agent integrations, Claude questions and the island redesign.
[Draft PR #87](https://github.com/eohnai/bunlet/pull/87) on `codex/opencode-event-recovery` adds OpenCode idle handling and resumed child grouping. Local review found and fixed a late rejection that could start another ancestor lookup after the [500 ms budget](specs/sessions/opencode-setup.md#decisions).
The merged UI still needs a live pass. The running Bunlet process predates the last build and owns both reply and event sockets.

## Next

1. Before merging [#87](https://github.com/eohnai/bunlet/pull/87), reconnect OpenCode in a test setup and verify upgrade, nested sessions and return navigation from a real terminal.
2. Once no replies are pending, quit the older build and run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh`. Check [Claude questions](specs/actions/local-responses.md#open-work), keyboard focus, handoff and approvals across two sessions.
3. Check the [island](specs/notch/session-island.md#open-work), activity bar, floating monitor, pet docking and light/dark Settings. Verify Antigravity return navigation.
4. Start new feature work from updated main on a separate branch. Propose [test sessions in Settings](ROADMAP.md#explore-after-that) first so questions and approvals can be previewed without live agents. Get task-list approval before implementation.
5. Compare session-aware alerts and reachable child requests with the [roadmap priorities](ROADMAP.md#next-up) before choosing the following feature.

## Blockers

- `command -v opencode` returned no path (exit 1). Live plugin and terminal checks remain open.
- Stale: `docs/specs/README.md` says questions stay in the agent. Claude Code questions can be answered in the expanded island when enabled. The [local responses spec](specs/actions/local-responses.md) describes the current behavior.
