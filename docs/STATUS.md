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

[CI](specs/automation/ci.md) checks draft code and skips the macOS jobs for documentation and matching PR merges.

The [release workflow](specs/settings/software-updates.md) publishes to the public `eohnai/bunlet` repository. Bunlet can update itself from there.

Five agents share one question editor. Claude Code and OpenCode use native channels. Codex, Grok Build and Antigravity require opt-in and manual registration of the Bunlet MCP tool.
The [response spec](specs/actions/local-responses.md) covers agent differences and native handoff.
The OpenCode plugin keeps resumed child grouping and retires approvals at idle while waiting for an explicit result.

## Next

1. Decide the two open [approval row](specs/notch/session-cards.md#open-work) questions: what Escape does, and whether the row shows the rule **Always allow** saves.
2. Check [OpenCode](specs/sessions/opencode-setup.md#open-work) in a disposable OpenCode 2 setup. Verify reconnect, restart, one-time approval, native and local question answers, multi-select values, handoff, nested sessions, terminal return and removal.
3. In the installed app, check the approval buttons by mouse and **Always allow** with Claude, then Claude questions, two-session routing and handoff. Verify Grok Build and Antigravity return navigation and native responses.
4. Check the Holland Lop icon in Finder and the menu bar. Review the [island](specs/notch/session-island.md#open-work), floating monitor, quota bars, pet docking and Settings in light and dark appearance.
5. Verify [question tool](specs/actions/local-responses.md#open-work) setup and delivery in Codex, Grok Build and Antigravity. Check simultaneous calls, cancellation, native fallback and deadlines.

## Blockers

- The [OpenCode checks](specs/sessions/opencode-setup.md#open-work) need OpenCode 2. This Mac has no `opencode` command or app.
- Swipes, keyboard focus, sleep and agent client checks remain open.
