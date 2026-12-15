# Status

## Now

Pausing connection monitoring also cancels queued file checks.

[Agent connection health](specs/sessions/integration-health.md) shows recovery steps for all five agents and marks missing runtimes as **Not installed** in grey.
Bunlet detects pending Codex hook review, rechecks configuration changes and warns once when a working connection is blocked.

The default [desktop pet](specs/pets/pet.md) is the animated White Holland Lop. Settings → Pet loops all seven
poses of the selected pet below Custom Pet. Existing selections and the lionhead icon stay unchanged.

[Create with AI](specs/pets/custom-artwork.md) copies a prompt for your image generator and imports the finished
PNG. Bunlet checks each frame on the Mac.

[Statistics](specs/telemetry/statistics.md) shows local Claude Code and Codex totals by agent, model and day,
recent output speed and an optional cost estimate. The optional [activity strip](specs/notch/session-island.md#decisions)
shows CPU, GPU, memory and output speed below the expanded island header. Clicking it opens Statistics. The strip,
the Statistics page’s Mac gauges and token counting each have their own switch, off by default.
Resuming token counting skips cleared and paused activity. The 90-day history expires even when counting is off.

The **Warm Hardware Companion** UI revamp is implemented and unit-tested. It introduces Bunlet's custom minimalist
lionhead rabbit mark (`BunletMark`) across the pill, session rows, menu bar, and Settings; warm obsidian/stone-ivory
island surfaces with WCAG AA+ text contrast; interruptible SwiftUI springs, 1:1 rubber-band pill pull-down to detach
the pet, notch dock-target highlighting, and anchored pet-panel transitions; scannable tool-approval summaries with
collapsible raw JSON, differentiated approval buttons with keycap hints, and plain-English status copy; and an adaptive
Light/Dark native macOS Settings window with translucent sidebar material, direct agent row drill-down, and consolidated
navigation. Display lookup was also extracted out of `NotchPanelController` into `NotchDisplayLookup`, and pet surface
views out of `PetPanelController` into `PetSurfaceView`.

[Pull request #64](https://github.com/eohnai/bunlet/pull/64) is merged, along with clickable quota badges and Antigravity
observation/setup ([Antigravity setup](specs/sessions/antigravity-setup.md)). An Antigravity turn that stops with an error now
ends and shows **Failed** instead of staying working, and Cursor stays observation-only without reply previews
([observation-bridge](specs/sessions/observation-bridge.md#decisions)).

Island and resource behavior are updated and unit-tested: an alert closes only an island an alert opened, never one
the user opened; `QuietSessionScheduler` removes expired quiet sessions on schedule without waiting for another event;
`EventBridgeServer` waits on a wake pipe with no idle polling and reports a failed socket in integration health; Low
Power Mode pauses pet frame playback and working breathing; `UsageStore` keeps each provider's newest reading until
Bunlet quits and clears it on sign-out or account change; narrow quota strips fall back and clip without overflowing;
and `scripts/check-event-contract.py` / `scripts/check-event-bridge.py` cover non-Otty terminal metadata. Active Codex sessions
share a connection that refreshes quota on App Server notifications and clears stale limits on an account change
([Codex allowance](specs/usage/codex-allowance.md#decisions)).

OpenCode is observed through one owned plugin file, `~/.config/opencode/plugins/bunlet.js` ([OpenCode setup](specs/sessions/opencode-setup.md)). It is unit-tested, and the generated plugin was run under Node and Bun against a fictional OpenCode context. OpenCode is not installed on this Mac, so it has not been checked against a real OpenCode.

## Next

See the [roadmap](ROADMAP.md) for proposed features and the decisions behind their priority.

1. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh` and inspect the revamped UI on
   screen: island spring open/close, 1:1 rubber-band pet detach and dock highlight, session row hover/selection and
   approval cards, quota popover, and Settings in both Light and Dark macOS appearances.
2. While running the development build, also check [closing after an alert](specs/notch/session-island.md#open-work),
   the [fixed hook launchers](specs/sessions/codex-setup.md#open-work), clicking a quota badge, and Antigravity
   Connect/prompt/return/Remove against `/Applications/Antigravity.app`.
3. Install OpenCode and check Connect, a prompt, tool rows, Stop and Remove ([open work](specs/sessions/opencode-setup.md#open-work)).
4. Review the [locked-screen replies](specs/actions/locked-screen-replies.md) (Telegram) proposal when ready.

## Blockers

- None
