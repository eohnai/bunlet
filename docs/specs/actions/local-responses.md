---
summary: Answer Claude Code, Codex and OpenCode approvals from the island through verified local channels. Question replies are opt-in per agent. Follow-ups stay in the agent.
---

# Local responses

## Behavior

Bunlet answers an agent only through a live hook, plugin or tool channel, defined in
[local actions v1](../../contracts/local-actions-v1.md). The packaged `NotchPetActionHook` streams an offer to the app. `LocalActionController` shows an approval's buttons in its
[session row](../notch/session-cards.md), rechecks the session, turn when supplied and request against current store state when the
user clicks, and writes one reply. Lifecycle events, terminal input and transcripts are never used to respond.

Each agent has a separate opt-in for question answers
([decisions](#decisions)).

**Approvals.** Every agent has a Local Responses section under Settings → Agents. **Approve in Bunlet**
controls local approvals for Claude Code, Codex and OpenCode. The selected agent's settings show only its offers.
Grok Build and Antigravity explain where to review requests. The island and floating monitor use the same
[approval row](../notch/session-cards.md). The arrow releases the local offer and attempts to open that session without sending a decision.

Claude's `PermissionRequest` and, when enabled, Codex's
`PermissionRequest` show **Allow once** and **Deny** ([0025](#decisions)). **Always allow** appears only when Claude
sends permission suggestions. Its tooltip names the rule it saves, for example `Bash(git push:*)`. Allow once and Deny
never change saved permissions. Always allow returns Claude's own suggestions unchanged, which can save a rule in
Claude Code. Other agent policy still applies. Plan requests use the same controls as other tools.

Claude Code still shows its own approval prompt while Bunlet waits, so the user can answer in either place and the
first answer wins. Codex does not ask in its terminal when Bunlet answers its approvals.

**OpenCode.** Reconnect the [plugin](../sessions/opencode-setup.md) and restart OpenCode to upgrade.
Local approvals default off. A verified main-session permission shows the action, resources and **Allow once**.
The native prompt remains available. The plugin rechecks the session-scoped request before replying.
Denials, permanent rules and unsupported requests stay in OpenCode.

**On by default for Claude Code.** A new Claude Code setup, and a manual **Connect**, also install the response hooks
unless the user has turned Local Responses on or off before. An existing setup never gains them on its own. Codex
approvals stay in the terminal until the user chooses Bunlet.

**Questions.** Under Settings → Agents → the selected agent → Local Responses, **Answer questions in Bunlet**
defaults off for each agent. Enable monitoring first. Claude Code and OpenCode also require **Approve in Bunlet**.
Turning off one agent's question switch releases only its unsent questions.

Claude Code can offer a verified
`AskUserQuestion` offer from `PreToolUse`. Otherwise it releases the channel so Claude can ask normally.
A second `PermissionRequest` for that tool never offers an approval.

OpenCode keeps its native form open. Bunlet supports one to four visible fields with unique questions.
A plain string accepts typed text. A string with options or a multiselect accepts two to four choices,
with custom text only when permitted. Conditional, hidden, defaulted, numeric, external and other fields
that require unsupported validation leave the entire form in OpenCode. A duplicate label within a field
or a form over the [channel limits](../../contracts/local-actions-v1.md) also stays in OpenCode.

For Codex, Grok Build and Antigravity, choose **Copy MCP configuration** and merge the bunlet entry into the agent’s configuration.
Restart the agent and ask it to use `ask_user`. The agent decides when to call the tool. Native questions stay in the agent.
Tool calls show the agent name and a short request ID above the session list. Each call accepts one to four questions,
with free text or two to four choices and optional multi-select. **Ask in** closes the call and asks the agent
to repeat the question in the conversation. The agent may end the call early or decline to ask again.
To uninstall, turn off the toggle and remove the copied entry. Bunlet leaves the agent’s MCP configuration untouched.

Choose **Answer** to focus a single request in the shared editor. Number keys choose options when the island
has keyboard focus outside the text field. Return advances or submits. Custom text replaces the selected options. A clipped answer blocks submission until corrected.
**Sessions** or Escape leaves the editor and preserves the in-memory draft until the request ends.
**Answer in Claude** or **Answer in OpenCode** closes the pending channel without a reply and attempts to open that session.
Bunlet can remind once after five minutes. The 30-minute deadline starts at the offer and continues across pages without a countdown. Hiding the island for the detached pet, sleep, disabling
questions or stopping the island releases unsent questions. A sent reply cannot be recalled or retried.
The last page stays visible and read-only while sending. After the helper confirms the write, the island shows a status for one second before returning to sessions.
OpenCode shows a paper plane and **Sent to OpenCode plugin**. Its approval row waits for OpenCode to resolve the request.
Other agents show a checkmark and **Answered** or the number of answers sent. This confirms the send only. Uncertain or expired requests keep their status visible.

**Follow-ups.** None. The installed `Stop` group still runs the helper, but Bunlet makes no offer, so a finished turn is
never held open. Bunlet never types into a terminal pane.

## Requirements

- Nothing is sent without an explicit click, or a key pressed in the focused question form.
- A native request with a missing tool-use ID needs exactly one matching event. Competing or already-answered requests are
  unavailable.
- Helper receipt, agent acceptance and the request being resolved are reported separately. Uncertain delivery is never
  replayed.
- At most 32 open channels and 128 queued delivery events. Overflow closes channels rather than losing identity.
  Approvals wait at most 60 seconds. Questions wait at most 30 minutes.
- Incoming requests never activate the app.
- Claude and Codex response hooks have their own ownership record. OpenCode uses its owned plugin. Disconnect turns responses off before removing hooks.
- Grok Build and Antigravity do not offer a pending permission through the installed hooks.

## Open work

### Implementation

- [x] Share approval controls across agents and support opt-in OpenCode Allow once with a live request recheck.
- [x] Map OpenCode forms to the existing question editor where the fields and reply types match.
- [ ] Check whether Codex App Server can hand existing sessions' questions to Bunlet with the user's consent.
- [ ] Recheck Grok Build and Antigravity for native pending requests that support a single, targeted reply.
- [ ] Decide whether Connect should stop installing the `Stop` group. Removing
  them changes the owned scope that existing setups check.

### Verification

- [ ] Verify the MCP question tool with real Codex, Grok Build and Antigravity clients, including cancellation and handoff.
- [ ] Verify OpenCode 2 with simultaneous native prompts, handoff, expiry, disconnect and a plugin upgrade.
- [ ] Verify a real OpenCode 2 form with questions off and on, including native resolution, handoff, multi-select values and submission.
- [x] Confirm a real Codex PermissionRequest accepts both Allow once and Deny replies from Bunlet.
- [ ] Exercise suggestion-backed Always allow on a real Claude request and check its tooltip names the rule.
- [ ] Check terminal fallback with questions off, then verify Submit and Answer in Claude with questions on.
- [ ] With two sessions in one folder, confirm expiry, cancellation and disconnect cannot deliver a reply to the other session.

- Proposed, not accepted: reply through a paired Telegram bot while the screen is locked
  ([0038](../../ROADMAP.md#replies-while-locked)).

## Decisions

- **Identify the OpenCode plugin as the recipient.** The helper writes to the plugin before the plugin rechecks the request.
  OpenCode can resolve the request elsewhere or reject the reply. Only claim delivery to the plugin at this stage. (2026-12-17)

- **Keep tool questions independent of native sessions.** A separate Codex App Server cannot see another server’s active ephemeral thread. MCP calls supply a reply channel without a verified session binding. Use the shared editor and route answers only to the requesting call. This avoids matching sessions by folder or focus. (2026-12-16)
- **Share the Claude Code editor with OpenCode.** Keep paging, drafts, focus, reminders and handoff consistent. Require independent consent and leave incompatible forms intact in OpenCode. This extends the [original plugin scope](../sessions/opencode-setup.md#decisions). (2026-12-16)
- **Keep form values in the plugin.** A label may differ from its provider value or contain commas. Pass selected labels as a list and recheck the live field bindings before replying. (2026-12-16)

- **Use one approval workflow across providers.** Keep the settings location, request row and return action consistent. Show each decision only where it has the same effect. (2026-12-16)
- **Allow once for OpenCode.** [Reject](https://opencode.ai/docs/permissions/) can reject other pending permissions in the session. Leave it in OpenCode so a click on one row can affect only that request. This replaces the [observation-only limit](../sessions/opencode-setup.md#decisions) for verified permissions. (2026-12-16)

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
