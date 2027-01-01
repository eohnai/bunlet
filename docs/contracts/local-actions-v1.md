# Local actions v1

How Bunlet holds an agent's request open and returns one explicit reply. The one-way observation helper and its 250 ms
deadline are separate and unchanged. The [local responses spec](../specs/actions/local-responses.md) describes the
user-facing behavior.

## Concrete provider channels

Claude Code answers through three hooks:

- PermissionRequest: Allow once and Deny return only the decision. Always allow appears when Claude sends
  `permission_suggestions`, and returns them unchanged as `updatedPermissions`. Bunlet never writes rules of its own or
  changes the permission mode. Provider deny/ask policy still applies.
- PreToolUse for AskUserQuestion: return the original questions/input plus user answers in updatedInput,
  paired with allow. That allow answers this tool invocation. It is not a persistent permission grant.
  The receiver closes the question channel without output unless the user opted in and the island is available
  ([local responses](../specs/actions/local-responses.md#decisions)).
- Stop: an explicitly submitted follow-up is returned as the blocking reason for this waiting Stop
  invocation. It continues the exact existing prompt as hook feedback, not as a new user-role turn.
  Bunlet currently makes no follow-up offer, so this hook exits without output and the turn ends normally
  ([local responses](../specs/actions/local-responses.md#decisions)).
  stop_hook_active=true never opens another window, preventing an automatic continuation loop.

Codex answers approvals through PermissionRequest, when **Approve in Bunlet** is enabled
([0025](../specs/actions/local-responses.md#decisions)). It offers Allow once and Deny. Grok Build and Antigravity keep approvals in the agent.

`NotchPetActionHook --mcp` accepts `codex`, `cursor` (Grok Build) or `antigravity`. Each stdio process serves
one pending `ask_user` call at a time. A newline-terminated `{"bunletQuestion":"codex"}` probe with the configured
provider must receive `ready` before any question data crosses the socket. Monitoring, question consent and an
available island are required. The helper supplies a fresh UUID and a private `mcp:<UUID>` correlation key.
The tool accepts no session, turn or routing arguments. The live call is the sole authority for this reply.
A successful result contains an ordered JSON array of labels or text per field. Handoff returns a tool error asking
the caller to ask directly. Cancellation and EOF close the socket. A receipt confirms the stdout write only.

OpenCode 2 uses the [plugin permission API](https://opencode.ai/docs/build/plugins/server).
The plugin starts the action helper separately from observation. The helper probes the private socket with
`{"opencode":1}` and forwards `ready` only while OpenCode monitoring and response consent are active.
All three control messages (probe, ready and once) end with a newline. The plugin then sends a JSON object
containing sessionID, id, action and resources on stdin, limited to 16 KiB and 1–32 nonempty resources.
A successful `once` output allows one recheck of the same action and resources via `ctx.permission.get`.
Only an unchanged pending request gets `ctx.permission.reply` with decision `once`. Native resolution,
idle, a new turn, session stop, expiry and plugin shutdown invalidate the pending exchange. The helper receipt confirms the
write to the plugin. OpenCode's subsequent observation confirms resolution.

OpenCode questions use the same helper with `--agent opencode --form`. A separate `{"opencodeForm":1}` probe
requires question consent for OpenCode and an available island. A permission probe cannot authorize a form.
The plugin checks the main session and [pending forms](https://opencode.ai/docs/build/plugins/server) with
`ctx.session.form.list` and `get`. It sends at most 16 KiB of session ID, form ID and projected questions after
`ready`. The helper returns an ordered JSON array with either `labels` or `text` per field. The plugin
checks the pending form and its bindings again, maps labels to their original values, and calls
`ctx.session.form.reply` once. A multiselect reply stays an array, including a single custom answer.
Handoff closes the local exchange without cancelling the native form.

These are documented hook interfaces ([Claude](https://code.claude.com/docs/en/hooks),
[Codex](https://learn.chatgpt.com/docs/hooks)), not a transcript reader, a new-session launcher, typing into a terminal or an
automatic reply.
Missing terminal metadata never disables a valid held Claude callback.

## Identity and authority

NotchPetActionHook is separate from NotchPetHook. It projects one bounded actionable invocation into
an offer on a private actions-v1.sock stream. Each offer has version, provider, session ID, prompt/turn
ID when supplied, hook kind, tool identity where supplied, random request UUID and capture timestamp. The live socket
is the return route to that exact invocation. A folder/path is never used as routing identity.
Same-user IPC restricts peers but does not authenticate provider binaries.

For native offers the app requires fresh matching authoritative SessionStore evidence for the same provider/session/turn.
Only OpenCode omits the turn, requiring an exact session and a `permission:` or `form:` prefixed request ID instead.
Permission/questions must match exactly one confirmed pending request. Ambiguous matches and competing
offers for the same observed request are unavailable. Stop replies require that turn's response-ready
observation and no unresolved requests. Offers may briefly await observation delivery, never create a
session themselves. Ended and paused sessions withdraw capability. Request details and drafts live
only in action memory, outside observation data, diagnostics, telemetry and disk.

## Bounds and failure behavior

Wire frames: newline-delimited JSON objects, at most 65536 bytes, depth at most 64, no duplicate keys.
Raw hook input: at most 256 KiB with 250ms read deadline. Tool-input details: at most 16 KiB. At most four
questions, four options each. Individual question/answer text at most 2000 UTF-8 bytes, labels 128 and
descriptions 1024. Follow-up text: at most 8192 bytes. No raw assistant text/transcript path is projected.
Only main-session callbacks are accepted. Subagent callbacks remain unsupported.

At most 32 connections/offers at once. Initial connect/write/read waits are bounded. The user decision
window is up to 30 minutes for questions and 60 seconds for approvals. Each managed command allows 15 extra seconds. New channels after pause have
new generations. Pending old sockets are cancelled. Incoming offers never activate a window or take focus.
Answering never takes keyboard focus.

Response identity includes offer UUID and a fresh decision UUID. A record dispatches at most once.
The helper validates the response against its original offer and encodes provider JSON itself. It writes
bounded stdout, then acknowledges that write on the socket. The app labels this helper acknowledgement,
never provider acceptance. Transport loss after Send is uncertain, without replay. Lifecycle resolution
still requires subsequent observation. Sending cannot remove a pending request or mark working/success.
For Claude Code and Codex approvals, the helper acknowledgement marks the observed request as answered. The agent's next
tool or request event then closes it ([session state](../specs/sessions/session-state.md#decisions)).

Cancel/timeout/app loss before a decision emits no provider JSON and exits quietly: the normal terminal
permission/question flow or Stop behavior remains available. Cancellation after dispatch cannot revoke
a possible write and is labelled uncertain. Unsupported/malformed/oversized input also yields no decision.
No automatic denial, approval, follow-up, spool or retry. Drafts belong to the exact offer UUID and cannot
carry across a different request/session. Completed/expired records are bounded and transient.

## Integration

The app owns the optional action receiver/store beside lifecycle/usage services. Native request controls
read both stores and submit through the action service. Each provider has independent consent.
Three separately owned Claude groups invoke the interactive helper for PermissionRequest,
PreToolUse/AskUserQuestion and Stop. Codex has one group, for PermissionRequest. They use the existing guarded writer, separate ownership/journal
scope and normal trust flow. Lifecycle installation/removal remains separate. Disconnect
removes all unchanged owned scopes while preserving unrelated settings/Otty configuration.

**Always allow** and question replies have not been checked against real Claude Code requests
([open work](../specs/actions/local-responses.md#open-work)).

## Guarded setup and consent

Interactive actions use their own setup scope with actions-ownership-v1.json and
actions-pending-v1.json under the agent's private records directory/writer lock. Its exact
groups use 75 seconds except for the 1,815-second PreToolUse command matching only AskUserQuestion. Setup can upgrade an exact owned 75-second predecessor. Any known pending
scope recovers before another Claude settings write. Unknown/edited entries remain conflicts.

Claude Code's response hooks are added with a new setup or a manual lifecycle Connect, unless the user has chosen
before, and its confirmation says so. Connect actions also adds them on its own. Settings offers the same pending
approval controls as the island. Installation never sends an action. Consent per agent persists after Connect, Resume,
Pause or Remove. Codex and OpenCode approvals default off. The receiver runs while at least one
agent has both consent and monitoring on. Pause responses closes pending callbacks while retaining normal monitoring/hooks.
Remove actions disables consent before owned removal. Claude Disconnect disables it and removes actions,
any old status-line wrapper and lifecycle hooks in separate guarded operations. Partial removal remains paused.
