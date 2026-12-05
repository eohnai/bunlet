---
summary: Proposal to answer local agent requests through one paired Telegram chat while the Mac is locked.
---

# Replies while the screen is locked

Bunlet currently uses [local response channels](local-responses.md). This proposal would add a default-off Telegram
option to [Settings](../settings/settings.md#decisions). The reference uses a Lark bot backed by its company's
sign-in and backend. A personal Telegram bot would let Bunlet offer phone replies without running a server.
[Reference adoption](../../notes/reference-adoption.md#what-changed-in-0149)

## Proposed behavior

- **Pairing.** Paste a BotFather token into Settings. Save it in Keychain and show only the last four characters.
  Confirm a one-time code in a private chat, then accept messages and button presses only from that chat. Unpair
  removes the token and chat ID.
- **While locked.** Forward pending and incoming Claude permission requests and questions, plus Codex permission
  requests when **Codex approval location** is Bunlet. Show the agent, folder, tool and bounded request details. Offer **Allow once**,
  **Deny**, Claude's **Always allow** when available, and buttons for single-choice questions. Multiple-choice and
  text answers stay on the Mac.
- **Reply checks.** Each button carries a random, single-use ID without request details. Check the session, turn and
  pending request as for a local reply. The first valid answer wins. Remove the buttons after the answer and mark
  stale presses as already handled.
- **Expiry and unlock.** The current hook ceiling is 75 seconds. The proposal raises it to 10 minutes with a margin
  while locked and gives a pending request the ordinary 60-second rule when unlocked. Disable Telegram buttons on
  unlock. A sleeping Mac sends nothing.
- **Network and privacy.** Poll Telegram only while pairing or waiting for a forwarded reply. Telegram receives
  folder names and request details over bot chats that lack end-to-end encryption. A stolen bot token can expose
  updates and let someone edit messages. Explain those risks beside the switch and revoke a leaked token in BotFather.

Follow-ups, completion notices, unlocked forwarding, group chats and requests configured for terminal-only approval
stay outside the proposal.

## Tasks

- [ ] Decide whether to keep replies local, send notifications only, or support replies through one paired chat. Check
  both providers' hook timeout limits, macOS lock and unlock delivery, and real Codex permission replies before
  accepting the Telegram design.

## Decisions

- **Open:** Should Bunlet allow replies through one paired Telegram chat while the Mac is locked? Compare the
  local-only flow and a notification without reply buttons. The proposal trades away some privacy and can leave an
  agent waiting longer. (0038, proposed 2026-11-30)
