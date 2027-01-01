# Status

[Implementation](implementation/README.md) · [Verification](verification/README.md)

## Now

The [island](specs/notch/island-pages.md) opens on Sessions. Swipe or click to see [Tokens](specs/notch/token-page.md), [System](specs/notch/system-graphs.md) and [Keep Awake](specs/notch/keep-awake.md).
Every page has one height. The optional [quota badges](specs/notch/allowance-strip.md) sit in the header on all pages.
Check on a Mac that they stay clear of the camera, and that the opening motion and press highlights feel right.
Check slow swipes, quick reversals, keyboard focus and live alerts on a Mac. Compare System with Statistics across sleep and wake. Check the timer shortcut, menu Stop and quit during a run.
Temperature access and closed-lid support remain open.

[App verification](specs/automation/app-verification.md) drives an isolated copy through all four pages and one question.
Swipes, focus, real agents and sleep still need a check by hand.

[CI](specs/automation/ci.md) keeps draft code checks and combines Build and helper verification. The reduced
macOS checks for documentation and matching PR merges still need confirmation on GitHub.

The [release workflow](specs/settings/software-updates.md) targets the public `eohnai/bunlet` repository again.
The first published update still needs a live Sparkle check.

`feat/actions-local-responses` shares the question editor across five agents. Claude Code and OpenCode use native channels. Codex, Grok Build and Antigravity require opt-in and manual registration of the Bunlet MCP tool.
The [response spec](specs/actions/local-responses.md) covers agent differences and native handoff.
[PR #88](https://github.com/eohnai/bunlet/pull/88) targets main after #87 merged. The combined plugin keeps resumed child grouping and retires approvals at idle while waiting for an explicit result.

## Next

1. Check [OpenCode](specs/sessions/opencode-setup.md#open-work) in a disposable OpenCode 2 setup. Verify reconnect, restart, one-time approval, native and local question answers, multi-select values, handoff, nested sessions, terminal return and removal.
2. With no pending replies, quit the older build and run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh`. Check Claude and Codex approvals, Claude questions, two-session routing and handoff. Verify Grok Build and Antigravity return navigation and native responses.
3. Check the Holland Lop icon in Finder and the menu bar. Review the [island](specs/notch/session-island.md#open-work), floating monitor, quota bars, pet docking and Settings in light and dark appearance.
4. Verify [question tool](specs/actions/local-responses.md#open-work) setup and delivery in Codex, Grok Build and Antigravity. Check simultaneous calls, cancellation, native fallback and deadlines.

## Blockers

- [PR #88’s Tests job](https://github.com/eohnai/bunlet/actions/runs/49854313582/job/153621806770) failed in the Antigravity and Codex quota tests before coverage export. The [serial test run](specs/automation/ci.md#decisions) and coverage export still need confirmation on CI’s Xcode 26.5 runner.
- Swipes, keyboard focus, sleep and agent client checks remain open.
