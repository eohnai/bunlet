# Provider setup

How Bunlet installs, checks, repairs and removes its hooks for each agent, and removes the status-line
wrapper of earlier versions. Setup never grants hook
trust or changes permissions.

- Any agent version connects, with a floor of Codex 0.129.0 and none for Claude Code, Cursor CLI, Antigravity or OpenCode. Versions with
  recorded evidence (Codex 0.163.0 and 0.164.0, Claude Code 2.1.306) show as tested, and others as untested
  ([0026](../specs/sessions/codex-setup.md#decisions)).
- Check runs bounded, read-only version and configuration inspection on request, during setup and after [connection file changes](../specs/sessions/integration-health.md#decisions).
  Codex policy uses initialized app-server `config/read` and `configRequirements/read`, projecting
  only hook flags. For owned lifecycle hooks, `hooks/list` also checks trust. Launch uses `codex app-server`'s documented default stdio transport. No `--stdio`
  flag is sent. Missing/malformed/unsupported policy fields are unknown. A known disabled or
  managed-only policy prevents installation. Unknown policy permits an explicitly unverified
  installation, with clear guidance that hooks may not run. No settings are enabled automatically.
- Codex writes only hooks.json. Claude lifecycle writes only the hooks subtree in settings.json.
  Both use separately owned command groups, shell-quoted absolute launcher paths and timeout 3s.
  Cursor writes only `~/.cursor/hooks.json`, with one plain command entry for each of ten events and no timeout. Cursor has
  no hook policy that Bunlet can read, so its policy always shows as unverified.
  Antigravity writes only the top-level `"bunlet"` key of `~/.gemini/config/hooks.json`, with four events and a 5s
  timeout. Its other named hooks are preserved byte for byte, and the named hook’s disabled flag blocks setup
  ([0047](../specs/sessions/antigravity-setup.md#decisions)).
  OpenCode writes only `~/.config/opencode/plugins/bunlet.js`, a whole file Bunlet owns, and never `opencode.json`.
  Connect refuses an existing file of that name. Remove deletes the file only when its bytes match the record, through
  the same journal, so an interrupted deletion finishes on the next run. Its policy also shows as unverified
  ([0048](../specs/sessions/opencode-setup.md#decisions)).
  Each launcher runs the helper of the same name in the copy of Bunlet that started last ([0043](../specs/sessions/codex-setup.md#decisions)).
  The silent observer helper keeps its own 250ms deadline. Existing settings/statusLine are preserved
  byte for byte. No hook command is run during planning or setup.
- The same descriptor-relative guarded transaction owns locking, candidates, journal, digest and
  identity rechecks, recovery and removal for each provider. Ownership records include the provider.
  A record from another provider/configuration cannot be adopted. A saved record or journal matches by
  configuration path, folder inode and helper path. Its saved device number is not compared, because macOS can
  renumber a disk after a restart ([0042](../specs/sessions/claude-setup.md#decisions)).
  Checks within one operation still compare device and inode. Recovery/removal needs no CLI.
  An unchanged owned setup is idempotent. Missing/edited/duplicated owned groups are conflicts.
  Repair runs recovery and reinstalls only after exact ownership validation, never overwriting edits.
- Hook install/repair/remove and removing the old status-line wrapper are distinct operations. Claude lifecycle
  removal never removes or interprets statusLine. Nothing installs a wrapper any more
  ([0041](../specs/usage/claude-allowance.md#decisions)).
  `ClaudeStatusLinePlanner` owns that field only: at most 64 KiB, command at most 16 KiB, no NUL.
  It removes a wrapper only when the field holds the exact value in the record, whichever copy of Bunlet it names.
  The private quota ownership record/journal may contain the original value for exact restoration.
  It is never printed, logged, uploaded, or expanded into a full configuration backup.
  Lifecycle, quota and interactive-action journals use separate filenames under the same record directory/writer lock.
  A known pending operation in any scope recovers before another settings change. Unknown states
  stop all scopes. Disconnect pauses and disables responses, removes interactive actions, the old wrapper,
  then lifecycle entries. Bunlet reports a failure between scopes as partial removal, never rolled back over edits or blindly replayed.
- Monitoring preferences are per-provider. Pause immediately drops that provider's queued events/refresh, removes its sessions and
  does not remove hooks. Resume starts a new receipt cutoff. Queued old evidence cannot restore
  session state. Disconnect pauses first, then explicitly removes only owned configuration. Failures
  remain paused, with a recoverable message.
- Monitoring, allowance, hooks installed, policy, trust and actual delivery are separate evidence.
  No installed boolean means a provider session is connected. No silence means success.

Setup progress:

- Connect reports checking, saving and verification stages in Settings beside the provider.
- Post-save verification rereads configuration, helper availability and ownership. It reuses preflight
  version and policy evidence unless Codex lifecycle commands were installed or migrated. Those changes
  require a fresh trust check against the saved commands. An explicit Check always probes again.
- Setup errors remain visible without opening the provider's details.

Primary interface links:
[Codex hooks](https://learn.chatgpt.com/docs/hooks),
[Codex app-server](https://learn.chatgpt.com/docs/app-server),
[Claude hooks](https://code.claude.com/docs/en/hooks),
[Claude settings](https://code.claude.com/docs/en/settings).

Repair never reconstructs edited/deleted owned groups from guesses. Connect moves owned groups whose record names a
helper inside an app (`…/X.app/Contents/MacOS/<name>`) to the launcher of the same name, by exact removal and
reinsertion. Owned groups never move from one app to another. Removal uses the recorded path
and does not need that old helper or the provider executable to exist.

Interactive Claude setup owns PermissionRequest, Stop and an AskUserQuestion-only PreToolUse group,
using the separate action helper and 75-second provider timeout (60-second user window). Its exact
groups, ownership and journal never adopt lifecycle entries. Codex approvals use the same scope with one
PermissionRequest group. Consent defaults off and enables only after explicit opt-in. Pausing an agent cancels its
response channels. Resume alone does not install hooks. Action removal first disables responses. Failure stays disabled.
See [local actions](local-actions-v1.md) for the exact provider and receipt limits.
