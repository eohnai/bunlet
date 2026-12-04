# Status

## Now

`refactor` contains the Swift size check, the island hover and leave timing pilot, the app feature folders, and the `AgentSetup` and `HookReplies` target renames.
The [island timing decision](decisions/0044-pilot-island-hover-timing.md) covers hover-open and leave-to-close. Reveal, idle hiding, and notification auto-close are outside the pilot.

## Next

1. Review the branch against `main` and check the GitHub Actions **Required** result when a pull request is opened.
2. Review the [island timing pilot](decisions/0044-pilot-island-hover-timing.md) before deciding whether to extend it to reveal, idle hiding, or notification auto-close.
3. Add the [provider setup](../Sources/BunletApp/Settings/Connections/ProviderSetupController.swift) test for cancelling a write and retrying before the worker exits.
4. Split the files in the [size exception list](../scripts/swift-size-exceptions.json) by responsibility and lower or remove each ceiling as its file shrinks.
5. Verify [fixed hook launchers](decisions/0043-run-hooks-through-fixed-launchers.md) on the development Mac with Claude Code and Codex.

## Blockers

- Bunlet 0.2.0 **Check for Updates** gets HTTP 404 from the private Sparkle feed.
