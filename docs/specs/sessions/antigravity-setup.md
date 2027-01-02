---
summary: Bunlet installs, repairs and removes its owned Antigravity lifecycle hooks in `~/.gemini/config/hooks.json`, observes sessions across App, IDE and CLI, and returns to the owning surface on click.
---

# Connect Antigravity

## Behavior

Bunlet tracks Google Antigravity sessions across the Antigravity 2.0 Desktop App (`com.google.antigravity`), Antigravity IDE and Antigravity CLI (`agy`) through one global `~/.gemini/config/hooks.json` file. Connect inserts a single owned top-level named hook key (`"bunlet"`) pointing at Bunlet's fixed `NotchPetHook` launcher ([0043](codex-setup.md#decisions)), registering `SessionStart`, `PreInvocation`, `PostToolUse` (`*`) and `Stop`.

`AgentPathLocator` finds `agy` on `PATH` or in Antigravity's user install folders, and falls back to `/Applications/Antigravity.app` when no CLI is installed. `IntegrationHealthProbe` reads version from `agy --version` or the app bundle's `CFBundleShortVersionString` and validates Antigravity's named-hook JSON shape.
[Connection health](integration-health.md#decisions) reports an explicit `enabled: false` on Bunlet’s named hook and leaves it disabled.

`AntigravityEventAdapter` translates camelCase payloads into `HookEnvelopeV1` events:
- `SessionStart` → `.sessionStart` (using `conversationId` and `cwd` or `workspacePaths[0]`).
- `PreInvocation` with `invocationNum == 0` → `.userPromptSubmit` with a bounded `lastUserInput` preview; later invocations in the same turn are ignored so the turn timer does not reset.
- `PostToolUse` → `.postToolUse` with `toolCall.name` and `toolCall.id`. Bunlet never forwards tool arguments.
- When `rootConversationId` differs from `conversationId`, session start or the first invocation records the
  child on the root row. Child stop clears it. Child prompts, tools and failures never replace parent activity.
- `Stop` → `.stopFailure` on errors, maximum invocation counts or exhausted token budgets. User cancellations remain ordinary stops. The store applies either event to the current turn because Antigravity sends no turn ID.
- When no terminal or ancestor app is reported, `transcriptPath` / `artifactDirectoryPath` under `antigravity/` falls back to `com.google.antigravity`.

`HookHelper` emits `{}\n` on stdout for Antigravity so strict protojson parsing succeeds without altering any tool or continuation decision.

## Requirements

- Repeating Connect on matching entries returns unchanged; older app-bundle entries and legacy `0.3.0`/`0.3.1` entries that registered `PreToolUse` migrate cleanly to the current 4-event fixed-launcher shape.
- Sibling named hooks in `~/.gemini/config/hooks.json` are preserved byte for byte; unowned `"bunlet"` entries or other hooks naming `NotchPetHook` conflict and stay untouched.
- Setup and event projection never read Antigravity transcripts, artifacts or credentials.

## Out of scope

- Approvals, native questions and `Stop`-hook follow-up replies. Antigravity's `hooks.json` has no `PermissionRequest` or
  `AskUserQuestion` event. The optional [`ask_user` tool](../actions/local-responses.md#behavior) can send questions to Bunlet.
- Local token statistics. [Quota](../usage/antigravity-allowance.md) uses the separate CLI reader.
- Workspace-level `.agents/hooks.json` edits.

## Open work

- [ ] Verify end-to-end on this Mac against `/Applications/Antigravity.app` (Connect, prompt preview, turn timer, completion, click-to-return and Remove).

## Decisions

- **Use the [root conversation ID](https://antigravity.google/docs/hooks/) for child activity.** App 2.38.0+
  and CLI 1.5.22+ report it. Earlier payloads retain their own identity. Never infer a parent from a folder.

- **0047. Start with observation and return navigation only.** Antigravity's `hooks.json` covers App, IDE and CLI from one global file but has no `PermissionRequest` or `AskUserQuestion` hook. Matching Cursor's observation-only model delivers multi-surface tracking first; `Stop`-hook follow-ups stay out of scope for now. (2026-12-09)
- **Fail the current turn on an Antigravity `ERROR` stop.** Antigravity sends no turn ID, so `SessionStore` used to ignore its `StopFailure` and the row stayed working. The store now accepts `StopFailure` without a turn ID from Antigravity and applies it to the current turn, as it already does Antigravity's `Stop`, so the failure is no less attributable than a normal stop. A failed turn then shows **Failed** and plays the failure sound. Sending the error as a plain `Stop` was tried first and rejected by the user, because it showed a failed turn as a normal response. Claude still needs a turn ID, because it sends one and has subagents whose failures could otherwise end the parent's turn. (2026-12-11)
- **Omit `PreToolUse` from Bunlet's Antigravity hooks instead of emitting a permission decision.** Antigravity's `PreToolUse` contract requires `decision` (`"allow"`, `"deny"`, `"ask"`, or `"force_ask"`): emitting `{}` denied every tool call in live Antigravity runs, emitting `"allow"` would bypass permission prompts, and emitting `"ask"` would prompt on every tool. Observing `SessionStart`, `PreInvocation`, `PostToolUse` and `Stop` keeps `{}` valid everywhere without interfering with tool permissions. (2026-12-13)
