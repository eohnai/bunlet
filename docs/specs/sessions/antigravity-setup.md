---
summary: Bunlet installs, repairs and removes its owned Antigravity lifecycle hooks in `~/.gemini/config/hooks.json`, observes sessions across App, IDE and CLI, and returns to the owning surface on click.
---

# Connect Antigravity

## How it works

Bunlet tracks Google Antigravity sessions across the Antigravity 2.0 Desktop App (`com.google.antigravity`), Antigravity IDE and Antigravity CLI (`agy`) through one global `~/.gemini/config/hooks.json` file. Connect inserts a single owned top-level named hook key (`"bunlet"`) pointing at Bunlet's fixed `NotchPetHook` launcher ([0043](codex-setup.md#decisions)), registering `SessionStart`, `PreInvocation`, `PostToolUse` (`*`) and `Stop`.

`AgentPathLocator` finds `agy` on `PATH` or in Antigravity's user install folders, and falls back to `/Applications/Antigravity.app` when no CLI is installed. `IntegrationHealthProbe` reads version from `agy --version` or the app bundle's `CFBundleShortVersionString` and validates Antigravity's named-hook JSON shape.
[Connection health](integration-health.md#decisions) reports an explicit `enabled: false` on Bunlet’s named hook and leaves it disabled.

`AntigravityEventAdapter` translates camelCase payloads into `HookEnvelopeV1` events:
- `SessionStart` → `.sessionStart` (using `conversationId` and `cwd` or `workspacePaths[0]`).
- `PreInvocation` with `invocationNum == 0` → `.userPromptSubmit` with a bounded `lastUserInput` preview; later invocations in the same turn are ignored so the turn timer does not reset.
- `PostToolUse` → `.postToolUse` with `toolCall.name` and `toolCall.id`. Bunlet never forwards tool arguments.
- `Stop` → `.stopFailure` when `terminationReason == "ERROR"`, else `.stop`. The store applies either event to the current turn because Antigravity sends no turn ID.
- When no terminal or ancestor app is reported, `transcriptPath` / `artifactDirectoryPath` under `antigravity/` falls back to `com.google.antigravity`.

`HookHelper` emits `{}\n` on stdout for Antigravity so strict protojson parsing succeeds without altering any tool or continuation decision.

## Requirements

- Repeating Connect on matching entries returns unchanged; older app-bundle entries and legacy `0.3.0`/`0.3.1` entries that registered `PreToolUse` migrate cleanly to the current 4-event fixed-launcher shape.
- Sibling named hooks in `~/.gemini/config/hooks.json` are preserved byte for byte; unowned `"bunlet"` entries or other hooks naming `NotchPetHook` conflict and stay untouched.
- Setup and event projection never read Antigravity transcripts, artifacts or credentials.

## Out of scope

- Interactive local actions (approvals, questions or `Stop`-hook follow-up replies) — Antigravity's `hooks.json` has no `PermissionRequest` or `AskUserQuestion` event.
- Quota badges and local token statistics.
- Workspace-level `.agents/hooks.json` edits.

## Delivered

- [x] Add `Agent.antigravity`, `AntigravityEventAdapter` and Antigravity protojson stdout handling in `EventBridge`.
- [x] Add `AntigravityHookPlanner`, desktop-bundle/CLI discovery and version/config probing in `AgentSetup`.
- [x] Wire Antigravity into Settings → Agents, Connection Settings, session row badges and focus-aware suppression/return navigation in `BunletApp`.
- [x] End a turn that stops with `terminationReason == "ERROR"` and mark it **Failed**.

## Open work

- [ ] Verify end-to-end on this Mac against `/Applications/Antigravity.app` (Connect, prompt preview, turn timer, completion, click-to-return and Remove).

## Decisions

- **0047. Start with observation and return navigation only.** Antigravity's `hooks.json` covers App, IDE and CLI from one global file but has no `PermissionRequest` or `AskUserQuestion` hook. Matching Cursor's observation-only model delivers multi-surface tracking first; `Stop`-hook follow-ups stay out of scope for now. (2026-12-09)
- **Fail the current turn on an Antigravity `ERROR` stop.** Antigravity sends no turn ID, so `SessionStore` used to ignore its `StopFailure` and the row stayed working. The store now accepts `StopFailure` without a turn ID from Antigravity only and applies it to the current turn, as it already does Antigravity's `Stop`, so the failure is no less attributable than a normal stop. A failed turn then shows **Failed** and plays the failure sound. Sending the error as a plain `Stop` was tried first and rejected by the user, because it showed a failed turn as a normal response. Claude still needs a turn ID, because it sends one and has subagents whose failures could otherwise end the parent's turn. (2026-12-11)
- **Omit `PreToolUse` from Bunlet's Antigravity hooks instead of emitting a permission decision.** Antigravity's `PreToolUse` contract requires `decision` (`"allow"`, `"deny"`, `"ask"`, or `"force_ask"`): emitting `{}` denied every tool call in live Antigravity runs, emitting `"allow"` would bypass permission prompts, and emitting `"ask"` would prompt on every tool. Observing `SessionStart`, `PreInvocation`, `PostToolUse` and `Stop` keeps `{}` valid everywhere without interfering with tool permissions. (2026-12-13)
