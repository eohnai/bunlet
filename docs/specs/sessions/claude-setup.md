---
summary: Bunlet installs, repairs and removes its Claude Code lifecycle hooks, and removes the status-line wrapper of earlier versions.
---

# Connect Claude Code

## How it works

Claude Code follows the same automatic setup as Codex: on by default, connected at launch when none of Bunlet's hooks
are present, repaired when its owned entries drift, and picked up when the Claude desktop runtime appears later.

**Lifecycle hooks.** Connect adds command groups to `~/.claude/settings.json`, each running the helper with
`--agent claude`: the seven core events, `SubagentStart` and `SubagentStop`
([0025](../../decisions/0025-adopt-more-reference-behavior.md)), and `StopFailure`
([0030](../../decisions/0030-keep-requests-visible-and-report-failures.md)). Older owned installs gain missing groups in
place. Other settings, other apps' hooks, trust and permissions are untouched. Bunlet never sets `disableAllHooks` or
`allowManagedHooksOnly`.

**Old status line.** Bunlet used to wrap the `statusLine` command to read limits. It no longer installs or repairs that
wrapper ([0041](../../decisions/0041-read-claude-limits-through-claude-code.md)). After the launch check and after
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
  helper inside the app move to the launcher at the next launch ([0043](../../decisions/0043-run-hooks-through-fixed-launchers.md)).
- A record still matches after a restart renumbers the disk ([0042](../../decisions/0042-match-setup-records-without-the-device-number.md)).
- Setup never adopts an unowned entry that only looks like Bunlet's.
- Any Claude Code version connects. Version 2.1.306 is recorded as tested.

## Delivered

- [x] Manage Bunlet’s Claude lifecycle hooks and offer removal of an older Bunlet status-line wrapper.

## Open work

- [ ] Connect twice in a disposable Claude Code setup and confirm only Bunlet’s owned hooks change.
- [ ] Check recovery from an interrupted installation and handling of conflicting hook edits.
- [ ] Check workspace trust and verify StopFailure and subagent payloads in a real Claude session.
- [ ] Remove an old Bunlet status-line wrapper in a disposable setup and confirm the original command survives.

## Decisions

[Provider setup contract](../../contracts/provider-setup.md),
[0024](../../decisions/0024-repair-hooks-and-connect-quota-at-launch.md),
[0029](../../decisions/0029-automate-desktop-agent-setup.md),
[0031](../../decisions/0031-recover-a-replaced-claude-status-line.md),
[0041](../../decisions/0041-read-claude-limits-through-claude-code.md),
[0042](../../decisions/0042-match-setup-records-without-the-device-number.md),
[0043](../../decisions/0043-run-hooks-through-fixed-launchers.md).
