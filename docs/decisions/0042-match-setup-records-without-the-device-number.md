# 0042: Match setup records without the disk's device number

- Status: accepted
- Date: 2026-12-03
- Amends: the ownership record rules in the [provider setup contract](../contracts/provider-setup.md)

## Context

Each ownership record names its configuration folder by path, the device number of its disk, the folder's inode and
the helper path. Remove, Connect, Check and journal recovery required all four to equal the live values.

On 2026-12-03 Remove reported a conflict for Claude Code, and the Codex record had the same fault. Both records held device
16777234, but after the Mac restarted on 2026-11-28 the same folders, with the same inodes, were on device 16777233.
macOS can number a disk differently after a restart. Every saved record stopped matching, and Bunlet refused to change
its own hooks.

## Options

- **Match on path, inode and helper path, and stop comparing the saved device number:** no change to the record
  format. A different folder at the same path still has a different inode.
- **Save the disk's UUID instead of its device number:** stable across restarts, but changes the record format and needs
  a migration for every existing record.
- **Stop checking the folder's identity:** simplest, but Bunlet would no longer notice a configuration folder that was
  replaced at the same path.

## Decision

Match saved records on path, inode and helper path. The user approved this on 2026-12-03. Checks that run within one
operation still compare device and inode, because a disk is not renumbered while the operation runs.

## Consequences

- Records written before a restart keep working, and existing records need no change.
- A different disk mounted at the same path, with a folder that has the same inode, would be taken as the same folder.
  Bunlet still checks that the owned entries match the record exactly, so it would only touch its own entries.
