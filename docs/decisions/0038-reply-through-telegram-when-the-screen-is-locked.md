# 0038: Reply through Telegram when the screen is locked

- Status: proposed
- Date: 2026-11-30
- Would amend: [0037](0037-revamp-settings-to-match-reference-0-1-49.md) (adds a Telegram page)

## Context

The reference island 0.1.49 has a Lark page with one switch, "Reply via Lark when the screen is locked". While the Mac
is locked, the reference sends an agent's approval requests and questions to a Lark bot, and the user answers in Lark.
[Reference adoption](../notes/reference-adoption.md#what-changed-in-0149) describes how it works. Bunlet cannot use it:
the reference reaches Lark through its company's backend and an account sign-in.

The user asked whether Telegram could take Lark's place. Telegram's Bot API is free, needs no server of Bunlet's own, and
supports reply buttons. A personal bot belongs to the user alone.

Today Bunlet sends nothing off the Mac except update checks. Every reply goes through a local channel
([local responses](../specs/actions/local-responses.md), [local actions v1](../contracts/local-actions-v1.md)). Bunlet
holds a request open for at most 60 seconds, within a 75-second hook timeout, and then hands it back to the agent's
own prompt. The reference adoption notes list Feishu (Lark) notifications as not for Bunlet, and
[0021](0021-settings-scope.md) left the page out.

## Options

- **Keep replies local:** nothing leaves the Mac. Requests that arrive while the user is away wait in the terminal.
- **Notification only (ntfy, Pushover or Telegram without buttons):** the phone says that something is waiting.
  No one can approve from outside, so the risk is limited to what the message shows. The user still has to walk back.
- **Telegram with reply buttons while locked:** the user can approve, deny or answer from the phone. Request details
  leave the Mac, and the bot token can send replies to the Mac's agents, so both need guarding.
- **Lark like the reference:** needs the reference's company backend and sign-in. Not available to Bunlet.

## Proposal

Add a **Telegram** page after Sound, with one switch: **Reply through Telegram when the screen is locked**, default
off. It is a new channel for the same requests the island can answer today: Claude's permission requests and
questions, and Codex's permission requests when **Approve in** is Bunlet.

**Pairing.**

- The user creates a bot with Telegram's BotFather and pastes its token into Settings.
- Bunlet keeps the token in the Keychain, shows only its last four characters and never writes it to logs,
  `UserDefaults` or files.
- Settings shows a one-time code. The user sends `/start <code>` to the bot from a private chat. Bunlet records that
  chat's ID and confirms in the chat.
- Bunlet then acts only on messages and button presses from that chat ID, and ignores all others.
- **Unpair** deletes the token and the chat ID.

**While locked.**

- Bunlet notices the lock and unlock notifications. When the screen locks with the switch on, it sends every request
  already waiting, then each new one as it arrives.
- A message names the agent, the folder and the tool, with bounded tool details cut to fit Telegram's 4,096-character
  limit. Questions list their options.
- Buttons offer **Allow once**, **Deny** and, when Claude offers it, **Always allow**. A question gets one button per
  option for single choice. Multiple choice and custom text are not offered; the message says to answer on the Mac.
- Each button carries a short, random, single-use ID that maps to the request's offer and a fresh decision ID. It
  never carries the folder, the session ID or the request text.
- A press goes through the same checks as an island button: same session, turn and request, at most one dispatch.
  Bunlet then edits the Telegram message to show what was sent and removes its buttons. A press for an expired or
  answered request gets "Already handled".
- An answer given in the island first wins. The Telegram message is edited to "Answered on the Mac".

**Longer wait while locked.**

- The interactive hooks' timeout rises from 75 seconds to a ceiling long enough for a phone reply, proposed at 10
  minutes. It is only a ceiling. Bunlet still hands an unlocked request back after 60 seconds.
- While locked with the switch on, Bunlet holds requests until the ceiling, less a margin.
- On unlock, requests that are still waiting go back to the island under the normal 60-second rule, and their
  Telegram messages lose their buttons.

**Network use.**

- Bunlet asks Telegram for new messages by long polling only while it has something to wait for: during pairing,
  or while locked with a forwarded request open. Otherwise it makes no Telegram calls.
- No webhook, server or open port is used.

## Not included

- Follow-up text from Telegram.
- Completion notices.
- Notices while unlocked.
- Answering Codex requests whose **Approve in** is the terminal. The reference switches those to its own channel
  while locked; Bunlet would need a separate decision for that.
- Group chats.
- Other agents.

## Reasoning

- Telegram is the nearest personal equivalent of the reference's Lark bot.
- Long polling keeps everything outbound from the Mac.
- Binding to one paired chat, single-use button IDs and the existing reply checks keep a stolen message or a
  stranger's press from approving anything.
- Limiting it to a locked screen keeps the island the only channel at the desk.

## Consequences if accepted

- **Details leave the Mac.** Prompt-adjacent details, tool names, commands and folder names go to Telegram's servers.
  Bot chats are not end-to-end encrypted. The Settings page says so beside the switch.
- **The token is a key.** A press still has to come from the paired Telegram account. But anyone with the bot token
  can read and swallow the bot's updates, and can edit Bunlet's messages so a request reads differently from what the
  user approves. The token lives only in the Keychain. If it leaks, the user should revoke it in BotFather and unpair.
- **Agents wait longer.** A locked request that no one answers holds the agent for up to the ceiling instead of 75
  seconds. Hook installation and repair must write the new timeout, and Bunlet's own timeout recovery must accept it.
- **The Mac must be awake.** A sleeping Mac or a closed lid forwards nothing. Telegram updates that arrive after wake
  for expired requests are answered "Already handled".
- **Docs to update.** The contract, the local responses spec, [0037](0037-revamp-settings-to-match-reference-0-1-49.md)'s
  page list and ARCHITECTURE (a new outbound connection and a Keychain item) all change.
- **To verify first:**
  - The longest hook timeout Claude Code and Codex accept.
  - That the lock and unlock notifications arrive reliably on the development Mac.
  - The real payloads of Codex's `PermissionRequest` replies, which are still unverified.
