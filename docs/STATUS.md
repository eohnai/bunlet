# Status

## Now

The **Warm Hardware Companion** UI revamp is implemented and unit-tested. It introduces Bunlet's custom minimalist
lionhead rabbit mark (`BunletMark`) across the pill, session rows, menu bar, and Settings; warm obsidian/stone-ivory
island surfaces with WCAG AA+ text contrast; interruptible SwiftUI springs, 1:1 rubber-band pill pull-down to detach
the pet, notch dock-target highlighting, and anchored pet-panel transitions; scannable tool-approval summaries with
collapsible raw JSON, differentiated approval buttons with keycap hints, and plain-English status copy; and an adaptive
Light/Dark native macOS Settings window with translucent sidebar material, direct agent row drill-down, and consolidated
navigation. Display lookup was also extracted out of `NotchPanelController` into `NotchDisplayLookup`, and pet surface
views out of `PetPanelController` into `PetSurfaceView`.

[Pull request #64](https://github.com/eohnai/bunlet/pull/64) is merged, along with clickable quota badges and Antigravity
observation/setup ([Antigravity setup](specs/sessions/antigravity-setup.md)). A failed Antigravity turn leaves
its row working ([open work](specs/sessions/antigravity-setup.md#open-work)).

OpenCode is observed through one owned plugin file, `~/.config/opencode/plugins/bunlet.js` ([OpenCode setup](specs/sessions/opencode-setup.md)). It is unit-tested, and the generated plugin was run under Node and Bun against a fictional OpenCode context. OpenCode is not installed on this Mac, so it has not been checked against a real OpenCode.

## Next

1. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh` and inspect the revamped UI on
   screen: island spring open/close, 1:1 rubber-band pet detach and dock highlight, session row hover/selection and
   approval cards, quota popover, and Settings in both Light and Dark macOS appearances.
2. While running the development build, also check [closing after an alert](specs/notch/session-island.md#open-work),
   the [fixed hook launchers](specs/sessions/codex-setup.md#open-work), clicking a quota badge, and Antigravity
   Connect/prompt/return/Remove against `/Applications/Antigravity.app`.
3. Stop the [event receiver](../Sources/EventBridge/EventBridgeServer.swift) from polling every 10 ms ([resource efficiency](specs/notch/resource-efficiency.md#open-work)).
4. Decide whether an alert may close an island the user opened ([open work](specs/notch/session-island.md#open-work)), then whether hover reveal and idle hiding should move to `IslandTiming`.
5. Add the cancel-and-retry test for [ProviderSetupController](../Sources/BunletApp/Settings/Connections/ProviderSetupController.swift).
6. Install OpenCode and check Connect, a prompt, tool rows, Stop and Remove ([open work](specs/sessions/opencode-setup.md#open-work)).

## Blockers

- None
