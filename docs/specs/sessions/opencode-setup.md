---
summary: Bunlet installs, repairs and removes one owned OpenCode plugin file, `~/.config/opencode/plugins/bunlet.js`, for session monitoring, opt-in one-time approvals and compatible questions.
---

# Connect OpenCode

## Behavior

OpenCode has no hooks file. It loads every script in `~/.config/opencode/plugins/`, so Connect writes one file there,
`bunlet.js`, and never edits `opencode.json` ([0048](#decisions)). The script names Bunlet's fixed `NotchPetHook`
launcher ([0043](codex-setup.md#decisions)) and runs it with `--agent opencode` for each event, passing a small JSON
object on stdin. The helper then applies the same field limits and silent failure as for every other agent.

The plugin uses [OpenCode 2](https://opencode.ai/docs/build/plugins) and its [event API](https://opencode.ai/docs/build/api). It uses OpenCode's `export default { id, setup(ctx) }` plugin form:

| OpenCode source | Sent as |
|---|---|
| `session.created` event | `SessionStart`, with `location.directory` as the folder |
| `ctx.session.hook("prompt")` | `UserPromptSubmit`, with the prompt text cut to 4,000 characters |
| `ctx.tool.hook("execute.before")` / `("execute.after")` | `PreToolUse` / `PostToolUse`, with the tool name and `id` (older `callID` also works) |
| `session.execution.succeeded`, `.interrupted`, `session.idle`, `session.status` idle | One `Stop` per turn |
| `session.execution.failed` | `StopFailure` if it arrives before the idle fallback or another explicit result |
| `permission.asked` / `permission.replied` | Approval needed / resolved, matched by request ID |
| `form.created` / `form.replied` / `form.cancelled` | Question needed / resolved, matched by form ID |
| `session.text.ended` | Last bounded text preview on successful completion |
| `session.deleted` event | `SessionEnd` |

- Child sessions update the parent’s subagent count without showing a separate row.
- For a session resumed after OpenCode restarts, the plugin looks up its folder and parent chain with `ctx.session.get`.
  It visits at most 32 sessions within one 500 ms budget and stops on cycles.
- It runs one helper at a time, so a fast tool's end cannot reach Bunlet before its start. At most 64 events wait. Any
  beyond that are dropped, like any other missed delivery.
- The event helper stays silent. For [local approvals and questions](../actions/local-responses.md#decisions), a separate
  channel uses the sibling `NotchPetActionHook` launcher. OpenCode keeps its own prompt available.
  Reconnect and restart OpenCode after upgrading the plugin.
  A new turn, a terminal result, session deletion or plugin shutdown cancels outstanding offers.
  An idle signal delays the completion announcement but immediately retires pending offers.

`OpenCodeEventAdapter` accepts only the ten shared hook names and keeps the contract's fields. It shows OpenCode's lowercase
tool names capitalized (`bash` → `Bash`). A failure ends the current turn without forwarding error content.

`AgentPathLocator` finds `opencode` on `PATH`, in `~/.opencode/bin` or in the usual Homebrew and Node folders. The
connection check reads the version from `opencode --version`. It recognizes Bunlet's file by its first line, without
running or parsing the script.

## Requirements

- Connect creates `bunlet.js` only when no file of that name exists. Any other file of that name is a conflict, and
  Bunlet leaves it untouched.
- Repeating Connect on the current owned file changes nothing. Connect upgrades an exact earlier plugin after checking its launcher and ownership record. A file that names a helper inside an older Bunlet app moves to
  the launcher.
- Remove deletes the file only when it holds the exact bytes in the ownership record. An edited copy is a conflict
  and stays in place. Remove leaves the `plugins` folder.
- The deletion goes through the same locked, journaled transaction as every other agent. A removal interrupted after
  the file was deleted finishes on the next Check, Connect or Remove.
- Observation never includes tool input or output, form answers, permission details, transcripts or credentials.
  Only the [consented response channel](../../contracts/local-actions-v1.md) sends permission details or visible form questions.
  The plugin retains field keys and option values. A native answer or cancellation closes the matching form offer.

## Out of scope

- Incompatible forms, denials and permanent permission changes stay in OpenCode.
- Quota badges and local token statistics.
- `XDG_CONFIG_HOME`, project `.opencode/plugins/` folders and the system plugin folder.
- OpenCode's older plugin form, which exported functions returning `event` and `tool.execute.*` handlers.

## Open work

### Implementation

- [x] Preserve idle recovery and resumed ancestor grouping with local approvals. Upgrade exact owned copies of either earlier plugin.
- [ ] Find the OpenCode desktop app's bundle identifier and decide whether to return to it on click.

### Verification

- [ ] Check return navigation from a real terminal session.

## Decisions

- **Retire permission offers at idle.** The 250 ms grace period lets an explicit failure determine the result. A pending approval from that turn must not remain actionable during the wait. (2026-12-16)

- **Surface pending requests while OpenCode handles replies.** (Replaced for [one-time approvals and compatible questions](../actions/local-responses.md#decisions) on 2026-12-16.) The plugin can observe stable IDs without
  collecting form fields, answers or permission resources. Calling the provider reply API would need a
  separately consented response channel and validation of the live request. A notification alone cannot do that.

- **Prefer explicit execution results over idle.** Idle may arrive before the failure for the same turn.
  Wait up to 250 ms after the first idle before sending a fallback stop. A new turn or deletion flushes
  that fallback immediately. Send only one result per turn. Interruptions remain ordinary stops. (2026-12-16)
- **Resolve resumed ancestors within one budget.** A parent may itself be a child after restart.
  Bound the traversal to keep incomplete or cyclic session data from delaying delivery indefinitely. (2026-12-16)

- **0048. Own a whole OpenCode plugin file and delete it on removal.** OpenCode reads plugins from scripts, not from a
  hooks file. Writing `plugins/bunlet.js` leaves `opencode.json`, which may be JSONC, untouched, and owning the whole
  file makes removal exact. The setup transaction gained one path for this: an owned removal that returns empty
  configuration deletes the file, and only OpenCode may use it. (2026-12-10)
