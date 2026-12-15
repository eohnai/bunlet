# Codex lifecycle hook setup contract

How Bunlet adds, repairs and removes its own Codex hooks. The [provider setup contract](provider-setup.md) covers what
differs for Claude Code and Cursor, and the [Codex setup spec](../specs/sessions/codex-setup.md) describes what the user
sees. Approvals answered in Bunlet use a separate hook group ([local actions](local-actions-v1.md)).

## Before any change

- **Version.** Codex must report a version of 0.129.0 or newer. Versions without
  [recorded evidence](../notes/agent-event-compatibility.md) still connect and show as untested
  ([0026](../specs/sessions/codex-setup.md#decisions)).
- **Hook policy.** Bunlet asks the Codex App Server for its configuration and requirements, and reads only the hook flags.
  Disabled or managed-only hooks stop setup. An unknown policy is labelled unverified and does not.
- **Trust.** For owned lifecycle hooks the App Server’s `hooks/list` reports enabled and trust state by event,
  source path and command. Unknown responses cannot grant trust. Only the user reviews changed commands in Codex.
- **Folder.** Bunlet uses the effective `CODEX_HOME`. An invalid value stops setup instead of falling back to `~/.codex`. It
  opens only `hooks.json` there. It checks `config.toml` metadata for changes without opening it and never reads credentials or transcripts.
- **Launcher.** The [launcher](../specs/sessions/codex-setup.md#decisions) must be an executable regular file that only its
  owner can write.
- **Files.** Symlinks, files owned by someone else, files that others can write and files with unexpected metadata are
  refused. Configuration, ownership records and journals are each limited to 262,144 bytes.
- **JSON.** Malformed JSON, duplicate keys and hook entries in an unknown shape stop setup without a change.

## Owned entries

Bunlet adds one group to each of seven events: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PermissionRequest`,
`PostToolUse`, `Stop` and `SessionEnd`. Each group holds one command, the launcher's quoted absolute path with
`--agent codex`, and a timeout of 3 seconds.

New groups go after the existing ones. Every other byte of `hooks.json` stays as it was, so other handlers keep their order
and values. Connecting again with matching entries changes nothing.

## Ownership record

The user chose a separate record on 2026-10-28. Markers inside the entries were rejected, because a copied or edited entry
would keep its marker.

The record is `ownership-v1.json` in `~/Library/Application Support/NotchPet/Integrations/Codex/<hash of the folder path>/`.
The folder is private to the user. The record holds:

- the configuration path, the folder's device and inode, and the launcher path
- an installation ID
- each added group, exactly as written
- whether Bunlet created the file, the `hooks` object and each event list

A record matches by configuration path, folder inode and launcher path. The device number is not compared, because macOS
can renumber a disk after a restart ([0042](../specs/sessions/claude-setup.md#decisions)).

Before an update or removal, each recorded group must appear exactly once and unchanged. A missing, edited or duplicated
group, or any other command that names Bunlet's helper, is a conflict. Bunlet then leaves the file alone.

Two kinds of older record can be updated. One has fewer events than the current set. The other names a helper inside the
app, which moves to the launcher of the same name. Bunlet removes the recorded groups and adds the current ones in one write.

## Writing and recovery

A change takes these steps:

1. Take the writer lock and finish any interrupted change for this agent.
2. Build the new file and write it beside `hooks.json` under a temporary name.
3. Check that `hooks.json`, the record and both folders have not changed since they were read.
4. Save a journal, `pending-v1.json`, with the old and new record and the hashes of the old and new file.
5. Check again, then rename the temporary file over `hooks.json`.
6. Verify the result, save or delete the record, and delete the journal.

Cancelling works until step 4. After that the change finishes, or the journal stays for the next attempt.

Recovery compares the files with the journal. If `hooks.json` still has the old contents, Bunlet drops the change. If it has
the new contents, Bunlet finishes steps 5 and 6. Anything else needs the user, and Bunlet writes nothing.

The lock covers only Bunlet. Another program that writes `hooks.json` between the last check and the rename can lose its
change.

## Removal

Removal deletes only the recorded groups, after the same checks. It also deletes the event lists and the `hooks` object that
Bunlet created, if they are empty. It never deletes `hooks.json` or restores an old copy. It works when Codex or the recorded
helper is gone.

## Trust and health

Codex asks the user to review new hooks. Bunlet never approves them, writes trust records or uses a bypass option.

Installed hooks do not prove that Codex runs them. Only an event that reaches the app counts as delivery. Messages name a
kind of failure and the next step. They never show configuration, commands or program output.
