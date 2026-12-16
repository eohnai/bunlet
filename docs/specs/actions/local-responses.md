---
summary: Answer Claude Code and Codex approvals from the island through verified local channels. Claude questions are opt-in. Follow-ups stay in the agent.
---

# Local responses

## Behavior

Bunlet answers an agent only through a hook that waits for a reply, defined in
[local actions v1](../../contracts/local-actions-v1.md). The packaged `NotchPetActionHook` holds the agent's request
open and streams it to the app. `LocalActionController` shows an approval's buttons in its
[session row](../notch/session-cards.md), rechecks the session, turn and request against current store state when the
user clicks, and writes one reply. Lifecycle events, terminal input and transcripts are never used to respond.

Local question answers require separate Claude consent. Other agents keep their own questions
([decisions](#decisions)).

**Approvals.** Claude's `PermissionRequest` and, when **Codex approval location** is Bunlet, Codex's
`PermissionRequest` show **Allow once** and **Deny** ([0025](#decisions)). **Always allow** appears only when Claude
sends permission suggestions. Its tooltip names the rule it saves, for example `Bash(git push:*)`. Allow once and Deny
never change saved permissions. Always allow returns Claude's own suggestions unchanged, which can save a rule in
Claude Code. Other agent policy still applies. Plan requests use the same controls as other tools.

Claude Code still shows its own approval prompt while Bunlet waits, so the user can answer in either place and the
first answer wins. Codex does not ask in its terminal when Bunlet answers its approvals.

**On by default for Claude Code.** A new Claude Code setup, and a manual **Connect**, also install the response hooks
unless the user has turned Local Responses on or off before. An existing setup never gains them on its own. Codex
approvals stay in the terminal until the user chooses Bunlet.

**Questions.** Under Settings → Agents → Claude Code → Local Responses, **Answer questions in Bunlet**
defaults off. With Claude monitoring and local responses enabled, the island can accept a verified
`AskUserQuestion` offer from `PreToolUse`. Otherwise it releases the channel so Claude can ask normally.
A second `PermissionRequest` for that tool never offers an approval.

Choose **Answer** to focus a single request. Its one to four pages support single or multiple choices and
custom text, which replaces the selected options. A clipped answer blocks submission until corrected.
**Sessions** or Escape leaves the editor and preserves the in-memory draft until the request ends.
**Answer in Claude** closes the pending channel without a reply and attempts to open that session.
The 30-minute deadline starts at the offer and continues across pages without a countdown. Hiding the island for the detached pet, sleep, disabling
questions or stopping the island releases unsent questions. A sent reply cannot be recalled or retried.
The last page stays visible and read-only while sending. After the helper confirms the write, the footer shows a checkmark and **Answered** or the number of answers sent for one second before the island returns
to sessions. This confirms the send only. Uncertain or expired requests keep their status visible.

**Follow-ups.** None. The installed `Stop` group still runs the helper, but Bunlet makes no offer, so a finished turn is
never held open. Bunlet never types into a terminal pane.

## Requirements

- Nothing is sent without an explicit click or shortcut.
- A request with a missing tool-use ID needs exactly one matching event. Competing or already-answered requests are
  unavailable.
- Helper receipt, agent acceptance and the request being resolved are reported separately. Uncertain delivery is never
  replayed.
- At most 32 open channels and 128 queued delivery events. Overflow closes channels rather than losing identity.
  Approvals wait at most 60 seconds. Claude questions wait at most 30 minutes.
- Incoming requests never activate the app.
- Response hooks have their own ownership record. Disconnect turns responses off before removing hooks.
- Cursor (Grok Build), Antigravity and OpenCode have no local responses. None of them sends an approval event to
  Bunlet's hooks today.

## Open work

- [ ] Confirm a real Codex PermissionRequest accepts both Allow once and Deny replies from Bunlet.
- [ ] Exercise suggestion-backed Always allow on a real Claude request and check its tooltip names the rule.
- [ ] Check terminal fallback with questions off, then verify Submit and Answer in Claude with questions on.
- [ ] Decide whether Connect should stop installing the `Stop` group. Removing
  them changes the owned scope that existing setups check.
- [ ] With two sessions in one folder, confirm expiry, cancellation and disconnect cannot deliver a reply to the other session.
- Proposed, not accepted: reply through a paired Telegram bot while the screen is locked
  ([0038](../../ROADMAP.md#replies-while-locked)).

## Decisions

- **Keep question waiting bounded and quiet.** Claude cannot show its own prompt while the hook waits.
  A 30-minute limit gives users time to read multiple pages and releases an abandoned request without an answer.
  The managed command adds 15 seconds for delivery. Only an exact owned predecessor can be upgraded.
  The [island](../notch/session-island.md) can remind once after five minutes so a missed prompt does not require a running countdown.
  Approval timing is unchanged.

- **Return automatically after a confirmed send.** Keeping the selection visible avoids a layout jump. One second of feedback lets the user resume monitoring
  without dismissing a receipt. Leaving early cancels the return so it cannot interrupt another question.

- **Default Claude approvals to Bunlet on new setups.** Approvals are frequent, quick and
  fit a session row. Claude still shows its own prompt while Bunlet waits, so on-by-default never stalls someone who
  answers in the terminal. Follow-ups held every finished Claude turn open for up to 60 seconds, and pane replies typed
  text Bunlet could not recall, so both were removed. Codex stays opt-in because Bunlet answering replaces its own
  prompt. Other notch apps also install their hooks on first launch. This narrows decisions 0010 and 0025. (2026-12-16)
- **Keep permission controls compact.** One preview line (an edit path, a command or the tool name) identifies the
  request, cut in the middle so the end of a command stays visible, with a chevron to expand it. Leave diff and plan
  review in the originating app, where the user can see the surrounding code and conversation. The island never opens
  the target file.
- **Offer a dedicated island page only by choice.** Claude waits before displaying its own question while
  the tool hook is held. Separate consent keeps terminal users moving. The page is keyed by request ID so
  a new alert cannot redirect answers. The existing store owns drafts and transport phases. A presentation
  model owns pagination, avoiding duplicate state or another window. (2026-12-16)

- **0010. Include local approvals, structured answers and explicit follow-ups in the first release.** The user wanted
  to answer in Bunlet instead of returning to Otty each time and left SSH and cloud support optional. The 2026-11-06
  addendum allows documented bindings with runtime verification pending. Follow-ups removed and question answers made optional on 2026-12-16. (2026-10-28)
- **0025. Add explicit follow-ups in exact Otty or tmux panes and opt-in Codex approvals.** Prefer Claude's Stop reply
  first. An exact pane avoids typing into the frontmost app. Codex offers Allow once and Deny. Follow-ups and pane
  replies were removed on 2026-12-16. Opt-in Codex approvals remain. (2026-11-16)
