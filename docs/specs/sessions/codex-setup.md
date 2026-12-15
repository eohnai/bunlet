---
summary: Bunlet installs, repairs and removes its own Codex lifecycle hooks without touching anything else in hooks.json.
---

# Connect Codex

## How it works

Codex is on by default. At launch, and whenever its switch is turned on, Bunlet checks Codex once. If Codex is
found and none of Bunlet's hooks are present, Bunlet connects it without asking. If Bunlet's hooks are present and
recorded as Bunlet's own, it repairs any drift. If the ChatGPT desktop runtime is not installed yet, Bunlet keeps
checking while it runs ([0023](monitoring-controls.md#decisions),
[0024](#decisions),
[0029](monitoring-controls.md#decisions)).

Connect adds seven command groups to `hooks.json` in the effective `CODEX_HOME`, each running the helper's launcher
([0043](#decisions)). Entries from versions that named the helper inside the app move to the launcher at the next launch.
Bunlet records exactly what it added in a private ownership file under Application Support. Writes go through a
journal so an interrupted update can be recovered. **Check** is read-only. **Remove** deletes only entries that still
match the ownership record, and works even if Codex is no longer installed. Codex still asks the user to trust the
new or changed hooks, and Bunlet never bypasses that review. [Connection health](integration-health.md#decisions)
checks the seven commands through `hooks/list` and shows **Approval required** when review is pending.

Any Codex version from 0.129.0 connects. Versions with recorded evidence (0.163.0, 0.164.0) show as tested, and others
show as untested ([0026](#decisions)).

## Requirements

- Repeating Connect on matching entries changes nothing and adds no duplicates.
- A record still matches after a restart renumbers the disk ([0042](claude-setup.md#decisions)).
- Unrelated handlers, their order and all other JSON values are preserved byte for byte.
- Edited, missing, copied or ambiguous Bunlet entries are a conflict and are left untouched.
- Unsupported versions, disabled hooks, a missing helper, unsafe paths and invalid configuration produce a short
  message and no change.
- Inputs, outputs, ownership records and recovery data are each limited to 262,144 bytes. Duplicate JSON keys are rejected.
- Setup reads no credentials, authentication files or transcripts.
- Turning Codex off, Disconnect and Remove pause it, so the next launch does not add the hooks back.

## Out of scope

- Editing `config.toml` to enable hooks, or bypassing Codex's trust review.
- Coordinating with editors that change `hooks.json` at the same moment. The app lock covers only Bunlet's own writes.

## Delivered

- [x] Install and remove Bunlet's owned Codex hook entries while preserving unrelated configuration.
- [x] Test `ProviderSetupController`: cancel during a write, retry before the worker exits, and confirm only one write runs.

## Open work

- [ ] Start the development build, confirm Claude Code and Codex hooks move to the [fixed launchers](#decisions), and see
  events from both agents.
- [ ] Connect twice in a disposable Codex installation and run Check to confirm the owned hooks are installed once.
- [ ] Complete Codex hook review and confirm a fresh session appears in the island.
- [ ] Remove Bunlet's hooks and confirm unrelated entries survive.
- [ ] Repeat removal with a conflicting edit and check how Bunlet reports it.
- [ ] Before final workflow acceptance, verify hook trust, default-mode questions, explicit denial, graceful end,
  abrupt process loss, prose questions and what happens when Bunlet is not listening.

## Decisions

- **0009. Defer the seven remaining interactive Codex checks to final workflow verification.** Installed hooks and
  visible alerts let us verify the whole path. An isolated probe would cover only part of it. (2026-10-24)
- **0024. Repair matching owned hooks at start, including drift.** The absence-only check left recorded hooks broken.
  Extend repair to owned entries while leaving conflicts alone. Automatic Claude status-line forwarding was [replaced
  2026-12-03](../usage/claude-allowance.md#decisions). (2026-11-16)
- **0043. Point hooks at stable local launchers.** Installing a fresh copy or moving Bunlet otherwise leaves hooks
  naming an old bundle. Keep the existing entries and point the launchers at the last-started copy. (2026-12-03)
- **0026. Use format checks and a Codex version floor.** Exact version bindings blocked setup after routine updates.
  Accept Codex from 0.129.0 and valid Claude and Cursor versions. Mark untested versions and strictly validate events.
  (2026-11-16)

See [monitoring decisions](monitoring-controls.md#decisions) for setup triggers and [Claude setup
decisions](claude-setup.md#decisions) for ownership across restarts. The [setup
contract](../../contracts/codex-hook-setup.md) defines the ownership schema, journal and limits.
