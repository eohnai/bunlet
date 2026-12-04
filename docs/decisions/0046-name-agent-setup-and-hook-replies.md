# 0046: Name the agent setup and hook reply targets by responsibility

- Status: accepted
- Date: 2026-12-04
- Amends the internal target naming guidance in [0016](0016-use-bunlet-name.md).

## Context

The old `Integration` name gave contributors little direction when looking for hook setup or recovery.
`AgentActions` could describe actions taken by an agent as well as replies Bunlet sends to its waiting hook.

## Decision

Name the two library targets and their source folders `AgentSetup` and `HookReplies`. Rename the setup test
target to `AgentSetupTests`. The app source directory is `Sources/BunletApp/`, which SwiftPM uses for the
`NotchPet` target. The executable and bundle identities, helper names, preferences, and runtime paths retain
their published values.

## Reasoning

The names direct contributors to the owner of a specific task. `EventBridge` already describes the local
event transport, and `Usage` covers both quota readings and token counts. A wider target rename would have
more callers to update and little benefit for navigating the project.
