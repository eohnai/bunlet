---
summary: Approve or deny, answer questions and send follow-ups from the island, only through verified local channels.
---

# Local responses

## How it works

Bunlet answers an agent only through a hook that waits for a reply, defined in
[local actions v1](../../contracts/local-actions-v1.md). The packaged `NotchPetActionHook` holds the agent's request
open and streams it to the app. `LocalActionController` shows an action card, rechecks the session, turn and request
against current store state when the user presses Send, and writes one reply. Lifecycle events, terminal input and
transcripts are never used to respond.

**Permissions.** Claude's `PermissionRequest` and, when **Codex approval location** is Bunlet, Codex's `PermissionRequest`
show **Allow once** and **Deny** ([0025](#decisions)). **Always allow**
appears only when Claude sends permission suggestions. The card shows bounded tool-input details first. Allow once
and Deny never change saved permissions. Always allow returns Claude's own suggestions unchanged, which can save a rule in
Claude Code. Other agent policy still applies.

The card shows a file path for edits and lets you expand commands in place. **Show raw input** reveals the
supplied arguments. Requests without a summary show the raw input directly. Plan requests use the same
permission controls as other tools.

**Questions.** Claude's `AskUserQuestion` is held at `PreToolUse`. The card shows up to four questions with their
options, single or multiple choice, and custom text. An answer over 2000 bytes is trimmed, and Submit stays off until
that answer is edited or replaced by an option. Send returns the original questions with the user's answers.
Cancel or expiry hands the question back to Claude's normal flow.

**Follow-ups.** After a finished Claude turn with no pending request, the Stop hook stays open for up to 60 seconds.
Text the user sends becomes feedback on that same turn, not a new turn. After the window, or for other agents, Bunlet
types the text as one line plus Return, but only into an Otty or tmux pane it can address without focus. It never types
into the front window. Cancel is off while the text is being typed, because a terminal command cannot be recalled. A
failed send keeps the draft and warns that the text may already be in the pane.

## Requirements

- Nothing is sent without an explicit Send. Drafts live in memory, tied to one request.
- A request with a missing tool-use ID needs exactly one matching event. Competing or already-answered requests are
  unavailable.
- Helper receipt, agent acceptance and the request being resolved are reported separately. Uncertain delivery is never
  replayed.
- At most 32 open channels and 128 queued delivery events. Overflow closes channels rather than losing identity.
  Requests wait at most 60 seconds.
- Incoming requests never activate the app. Respond opens the composer.
- Response hooks are opt-in, with their own ownership record. Disconnect turns responses off before removing hooks.
- Cursor CLI, Antigravity and OpenCode have no local responses.

## Delivered

- [x] Match an island reply to its session, turn and request before sending it through the waiting hook.

## Open work

- [ ] Exercise Allow once, Deny and suggestion-backed Always allow on real Claude permission requests.
- [ ] Confirm a real Codex PermissionRequest accepts both Allow once and Deny replies from Bunlet.
- [ ] Submit single-choice, multiple-choice and typed answers to Claude and confirm the waiting question receives them.
- [ ] Send a follow-up through Claude's waiting Stop hook and through an addressable Otty or tmux pane after it expires.
- [ ] With two sessions in one folder, confirm expiry, cancellation and disconnect cannot deliver a reply to the other session.
- Proposed, not accepted: reply through a paired Telegram bot while the screen is locked
  ([0038](locked-screen-replies.md#decisions)).

## Decisions

- **Keep permission cards compact.** An edit path and the tool name help identify the request. Leave diff and
  plan review in the originating app, where the user can see the surrounding code and conversation. The island
  keeps the original arguments available and never opens the target file.

- **0010. Include local approvals, structured answers and explicit follow-ups in the first release.** The user wanted
  to answer in Bunlet instead of returning to Otty each time and left SSH and cloud support optional. The 2026-11-06
  addendum allows documented bindings with runtime verification pending. (2026-10-28)
- **0025. Add explicit follow-ups in exact Otty or tmux panes and opt-in Codex approvals.** The user chose these after
  comparing the reference. Prefer Claude's Stop reply first. An exact pane avoids typing into the frontmost app. Codex
  offers Allow once and Deny. (2026-11-16)
