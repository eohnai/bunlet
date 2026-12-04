---
summary: Bunlet installs, repairs and removes its Claude Code lifecycle hooks, and removes the status-line wrapper of earlier versions.
---

# Connect Claude Code

## How it works

Claude Code follows the same automatic setup as Codex: on by default, connected at launch when none of Bunlet's hooks
are present, repaired when its owned entries drift, and picked up when the Claude desktop runtime appears later.

**Lifecycle hooks.** Connect adds command groups to `~/.claude/settings.json`, each running the helper with
`--agent claude`: the seven core events, `SubagentStart` and `SubagentStop`
([0025](../actions/local-responses.md#decisions)), and `StopFailure`
([0030](../notch/session-island.md#decisions)). Older owned installs gain missing groups in
place. Other settings, other apps' hooks, trust and permissions are untouched. Bunlet never sets `disableAllHooks` or
`allowManagedHooksOnly`.

**Old status line.** Bunlet used to wrap the `statusLine` command to read limits. It no longer installs or repairs that
wrapper ([0041](../usage/claude-allowance.md#decisions)). After the launch check and after
**Check**, Settings shows **Old Status Line** if a wrapper or its record is left. **Remove** restores the original command,
even if the copy of Bunlet it names is gone. If another app has replaced the wrapper, it clears only Bunlet's record.
Until then `NotchPetStatusLine` becomes the original command with its input, output and signals unchanged. It marks the
environment, and stops if it is called again from inside that command, so two apps that wrap each other cannot loop.

Lifecycle hooks, the old wrapper and local-response hooks share one writer lock and recover pending journals before
any change. Disconnect pauses intake first, then removes response hooks, the old wrapper and lifecycle hooks. A partial
failure stays paused and says what already happened.

## Requirements

- Edited, missing or duplicated owned entries conflict and are not rebuilt over the user's edits.
- Remove works from the ownership record even if the CLI or old helper is gone.
- Hooks run a launcher, so a moved or updated app needs no Remove and Connect. Entries from versions that named the
  helper inside the app move to the launcher at the next launch ([0043](codex-setup.md#decisions)).
- A record still matches after a restart renumbers the disk ([0042](#decisions)).
- Setup never adopts an unowned entry that only looks like Bunlet's.
- Any Claude Code version connects. Version 2.1.306 is recorded as tested.

## Delivered

- [x] Manage Bunlet's Claude lifecycle hooks and offer removal of an older Bunlet status-line wrapper.

## Open work

- [ ] Connect twice in a disposable Claude Code setup and confirm only Bunlet's owned hooks change.
- [ ] Check recovery from an interrupted installation and handling of conflicting hook edits.
- [ ] Check workspace trust and verify StopFailure and subagent payloads in a real Claude session.
- [ ] Remove an old Bunlet status-line wrapper in a disposable setup and confirm the original command survives.

## Decisions

- **0031. Preserve a replacement Claude status line and remove only Bunlet's record.** Repairing a replaced wrapper
  would override a newer owner. The old option to reinstall the wrapper explicitly was [replaced
  2026-12-03](../usage/claude-allowance.md#decisions). (2026-11-25)
- **0042. Match saved ownership by path, inode and helper path across restarts.** macOS renumbered the disk and made
  valid records look conflicting. A volume UUID would require migrating records. Checks within one operation still
  compare device and inode. (2026-12-03)

See [Codex setup decisions](codex-setup.md#decisions) for shared launch repair and launchers, [monitoring
decisions](monitoring-controls.md#decisions) for setup triggers, and [Claude allowance
decisions](../usage/claude-allowance.md#decisions) for the current quota source. The [provider setup
contract](../../contracts/provider-setup.md) defines ownership checks.
