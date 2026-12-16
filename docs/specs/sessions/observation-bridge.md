---
summary: The bundled hook helper delivers allowed agent event fields to the running app over a private Unix socket.
---

# Observe local agent events

## Behavior

Codex, Claude Code, Cursor CLI and Antigravity run Bunlet's bundled helper, `NotchPetHook`, from their lifecycle hooks, and
OpenCode runs it from Bunlet's plugin ([0048](opencode-setup.md#decisions)). Each runs it through a launcher that runs the helper of the copy that started last ([0043](codex-setup.md#decisions)). The helper
reads the hook's JSON from stdin, keeps only the fields the [version-1 contract](../../contracts/agent-events-v1.md)
allows, and makes one attempt to send them to the app. It always exits 0 without changing what the agent decides (and
emits `{}` on stdout only for Antigravity's protojson parser).

The app listens on `/private/tmp/notch-pet-<uid>/events-v1.sock`. The directory is mode `0700` and the socket `0600`,
and the server checks that the peer is the same user. Each provider has its own adapter that maps hook payloads to
version-1 events, and Claude's `prompt_id` becomes the turn ID. Accepted events pass through an inbox to the session store.

## Cursor CLI

Grok Build is the display name for the existing Cursor connection. Bunlet checks for `cursor-agent`, then
`grok`, then the desktop bundle. It preserves the `cursor` identifier, history, preferences and owned entries.
The [terminal hook contract](https://docs.grok.com/build/features/hooks) also reads Cursor-compatible files.
Its payload uses `hookEventName` and `sessionId`. Bunlet maps supported lifecycle events, tool names and
identifiers and drops tool inputs. The [Agents Window](https://cursor.com/docs/hooks) retains its original
conversation and generation fields. Bunlet does not register an additional hook file under `.grok`.

Connect adds a command for each of ten events in `~/.cursor/hooks.json`.
The [setup contract](../../contracts/provider-setup.md) covers ownership and removal.
The helper reports session start and end, prompt submission, tool activity and completion.
Shell and MCP events have before and after hooks. Cursor reports reads before access and edits after the change.
Bunlet shows the tool category without forwarding the command or file contents.
Cursor handles permissions and replies. Its stop event supplies no reply preview.

## Requirements

- Raw hook input is limited to 262,144 bytes and a frame to 16,384 bytes. The helper's whole run has a 250 ms
  deadline after launch, with 50 ms each for reading stdin, connecting and writing. The receiver allows 100 ms per frame.
- Invalid, oversized, stale, future-dated, truncated, unsupported or extra frames never reach the store.
- A successful helper exit does not count as delivery. Only an event that reaches the app does.
- The receiver sleeps until a connection or a stop request arrives. If its socket fails, it stops, removes its
  socket and reports the receiver unavailable in integration health instead of retrying.
- Quitting stops the receiver and removes only the socket it owns. Other files, symlinks and live listeners are left alone.
- The helper never forwards transcripts, commands or raw tool input. Prompt and reply previews are display-only
  ([0019](../notch/session-cards.md#decisions)).
- Missing terminal metadata is valid ([0012](pane-navigation.md#decisions)).

## Out of scope

- Session ordering and requests: [session-state](session-state.md).
- Installing hooks: [codex-setup](codex-setup.md), [claude-setup](claude-setup.md), [antigravity-setup](antigravity-setup.md) and
  [opencode-setup](opencode-setup.md).
- Replies to agents: the [actions specs](../README.md#actions).
- Persistent history, retries, acknowledgements and disk spooling.

## Open work

- [ ] On a Mac without Otty installed, send a prompt from Claude and from Codex in another terminal and confirm both events arrive.
- [ ] Launch Cursor from a terminal, submit a prompt and confirm its session appears.

## Decisions

- **Share the Grok Build connection with Cursor.** Keep one identity so older installs remain removable and
  sessions do not split after a rename. Keep provider permission handling intact. Do not add desktop
  subagent permission hooks just to count work. The documented stop example lacks a matching child ID.

- **Map only explicit Cursor errors to failed turns.** The [stop hook](https://cursor.com/docs/hooks) reports error, aborted or completed. A cancellation or missing status stays a normal stop. Keep the generation ID when available and discard error text.

- **Display only an explicit context reading.** The Claude adapter accepts an optional whole number from 0 through
  100 in `context_window.remaining_percentage` on a parent hook. It discards other context fields and invalid
  readings. Claude documents this field for its status line. Standard lifecycle hooks may omit it, so the row
  normally has no percentage. Bunlet leaves the status line alone and never estimates context from token totals.
  [Session state](session-state.md) defines when the reading expires. (2026-12-15)

- **0004. Use official lifecycle hooks and keep agent events separate from terminal navigation.** Controlled checks
  found structured events. Parsing transcripts or terminal output would tie live state to their formats. (2026-10-22)
- **0005. Send events through a small helper and a user-scoped Unix socket.** A socket needs no network port. A file
  spool would add cleanup and stale-event handling. (2026-10-22)
- **0025. Add Cursor CLI as an observation-only source.** The silent helper can show Cursor activity while leaving its
  existing prompts in the terminal. (2026-11-16)
- **Keep Cursor without reply previews (do not install `afterAgentResponse`).** Under the version-1 contract,
  `reply_preview` belongs only on `Stop`. Cursor's `stop` hook omits reply text, while `afterAgentResponse` fires
  separately on intermediate assistant messages mid-turn: mapping it to `Stop` would end active turns early, and
  adding a dedicated event would spawn the helper on every mid-turn message and break existing `CursorHookPlanner`
  ownership records. Matching Antigravity and OpenCode keeps Cursor's observation-only footprint small. (2026-12-11)

See [session ordering](session-state.md#decisions) and [terminal independence](pane-navigation.md#decisions).
