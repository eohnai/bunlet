# Status

## Now

[Pull request #64](https://github.com/eohnai/bunlet/pull/64) is merged. It added the Swift size check, the feature folders in `Sources/BunletApp/` and the `AgentSetup` and `HookReplies` names, and moved decisions into the specs. A state machine, `IslandTiming`, decides when the island opens on hover and closes on leave or after an alert. Closing after an alert has not been checked in the running app.

Clicking any quota badge in the open island now toggles percent left and percent used across all badges, sharing the Display setting ([quota badges](specs/notch/allowance-strip.md)). Antigravity observation, `~/.gemini/config/hooks.json` setup, and click-to-return navigation are implemented and unit-tested ([Antigravity setup](specs/sessions/antigravity-setup.md)), awaiting a live check against `/Applications/Antigravity.app`.

## Next

1. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh` and check [closing after an alert](specs/notch/session-island.md#open-work). This points installed agent hooks at the development build, so also check the [fixed hook launchers](specs/sessions/codex-setup.md#open-work).
2. Stop the [event receiver](../Sources/EventBridge/EventBridgeServer.swift) from polling every 10 ms ([resource efficiency](specs/notch/resource-efficiency.md#open-work)).
3. Decide whether an alert may close an island the user opened ([open work](specs/notch/session-island.md#open-work)), then whether hover reveal and idle hiding should move to `IslandTiming`.
4. Add the cancel-and-retry test for [ProviderSetupController](../Sources/BunletApp/Settings/Connections/ProviderSetupController.swift).
5. Check on screen: clicking a quota badge toggles percent left/used, and Connect/prompt/return/Remove work for Antigravity against `/Applications/Antigravity.app`.

## Blockers

- None
