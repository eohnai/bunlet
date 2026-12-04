# 0043: Run hooks through fixed launchers

- Status: accepted
- Date: 2026-12-03
- Amends: the helper path rules in the [provider setup contract](../contracts/provider-setup.md) and the
  [Codex hook setup contract](../contracts/codex-hook-setup.md)

## Context

Hook entries ran a helper by its path inside the app, such as `/Applications/Bunlet.app/Contents/MacOS/NotchPetHook`.
The development build and the installed app share one ownership record per agent folder. When one copy connected, the
other copy found entries that named a different helper and reported a conflict. On 2026-12-03 the development Mac's
Claude Code entries named the development build, so the installed app could not repair them. A moved or re-downloaded
copy of the app had the same problem and needed Remove, then Connect.

## Options

- **A separate folder, socket and bundle ID for development builds:** the two copies never share records. Both still
  write their own entries, so testing hooks from a development build runs two helpers for every event.
- **Rewrite the entries to the starting copy at each launch:** no new files. Every switch between copies changes the
  hook command, which rewrites the agents' configuration and can make Codex ask the user to trust the hooks again.
- **Hooks run a fixed launcher that runs the helper of the copy that started last:** the entries never change after
  they move once. The launcher lives outside the app, and only one copy should run at a time because both use one socket.

## Decision

Hooks run launchers in `~/Library/Application Support/NotchPet/Launchers/`. The user approved this on 2026-12-03.

- Each launch of Bunlet writes `NotchPetHook` and `NotchPetActionHook` there, before automatic setup. Each is a short
  `/bin/sh` script, mode 0700, that runs the helper of the same name in that copy. A launcher that already holds the
  same script is left alone.
- If that copy is gone, the launcher prints nothing and exits 0, like a helper with nothing to send. It never answers
  an approval or question.
- The launchers keep the helpers' names, so the lookalike check still catches entries that name a helper elsewhere.
- Connect moves entries that match a record naming a helper inside an app (`…/X.app/Contents/MacOS/<name>`) to the
  launcher of the same name. This uses the same exact removal as an upgrade, so edited entries stay a conflict.
  Entries never move from one app to another.
- The old status-line wrapper keeps the app's own helper, because Bunlet only removes it
  ([0041](0041-read-claude-limits-through-claude-code.md)).

## Consequences

- Updates, moved copies and switching between the development build and the installed app need no Remove and Connect.
- The first launch of this version rewrites each agent's hook command once. Codex may ask the user to trust the new
  hooks once.
- Each hook starts a shell before the helper, which adds a few milliseconds.
- If two copies run at once, the hooks use the helpers of the copy that started last.
