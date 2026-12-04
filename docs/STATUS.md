# Status

## Now

[Pull request #64](https://github.com/eohnai/bunlet/pull/64) (`refactor` to `main`) is open. It adds the Swift size check, the feature folders in `Sources/BunletApp/`, the `AgentSetup` and `HookReplies` names, and moves decisions into the specs. A state machine, `IslandTiming`, decides when the island opens on hover and closes on leave or after an alert. Closing after an alert has not been checked in the running app.

## Next

1. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh` and check [closing after an alert](specs/notch/session-island.md#open-work). This points installed agent hooks at the development build, so also check the [fixed hook launchers](specs/sessions/codex-setup.md#open-work).
2. Check **Required** on #64, then review and merge it.
3. Decide whether an alert may close an island the user opened ([open work](specs/notch/session-island.md#open-work)), then whether hover reveal and idle hiding should move to `IslandTiming`.
4. Add the cancel-and-retry test for [ProviderSetupController](../Sources/BunletApp/Settings/Connections/ProviderSetupController.swift).
5. Move display lookup and shortcut registration out of [NotchPanelController](../Sources/BunletApp/Island/NotchPanelController.swift), the longest file in the [size exception list](../scripts/swift-size-exceptions.json).

## Blockers

- Bunlet 0.2.0 **Check for Updates** gets HTTP 404 from the private Sparkle feed.
