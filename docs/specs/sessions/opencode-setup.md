---
summary: Bunlet installs, repairs and removes one owned OpenCode plugin file, `~/.config/opencode/plugins/bunlet.js`, and observes OpenCode sessions through it.
---

# Connect OpenCode

## How it works

OpenCode has no hooks file. It loads every script in `~/.config/opencode/plugins/`, so Connect writes one file there,
`bunlet.js`, and never edits `opencode.json` ([0048](#decisions)). The script names Bunlet's fixed `NotchPetHook`
launcher ([0043](codex-setup.md#decisions)) and runs it with `--agent opencode` for each event, passing a small JSON
object on stdin. The helper then applies the same field limits and silent failure as for every other agent.

The plugin uses OpenCode's `export default { id, setup(ctx) }` plugin form:

| OpenCode source | Sent as |
|---|---|
| `session.created` event | `SessionStart`, with `location.directory` as the folder |
| `ctx.session.hook("prompt")` | `UserPromptSubmit`, with the prompt text cut to 4,000 characters |
| `ctx.tool.hook("execute.before")` / `("execute.after")` | `PreToolUse` / `PostToolUse`, with the tool name and `callID` |
| `session.execution.succeeded`, `.failed`, `.interrupted`, `session.idle`, `session.status` idle | One `Stop` per turn |
| `session.deleted` event | `SessionEnd` |

- A session with a `parentID` is a subagent's and is skipped.
- For a session resumed after OpenCode restarts, the plugin asks `ctx.session.get` once for its folder and waits at most
  500 ms.
- It runs one helper at a time, so a fast tool's end cannot reach Bunlet before its start. At most 64 events wait. Any
  beyond that are dropped, like any other missed delivery.
- It catches its own errors and never returns a value to OpenCode, so it cannot change a permission or a reply.

`OpenCodeEventAdapter` accepts only those six hook names and keeps the contract's fields. It shows OpenCode's lowercase
tool names capitalized (`bash` → `Bash`). A failed turn arrives as `Stop`, because OpenCode reports no turn ID and the
store ignores `StopFailure` without one.

`AgentPathLocator` finds `opencode` on `PATH`, in `~/.opencode/bin` or in the usual Homebrew and Node folders. The
connection check reads the version from `opencode --version`. It recognizes Bunlet's file by its first line, without
running or parsing the script.

## Requirements

- Connect creates `bunlet.js` only when no file of that name exists. Any other file of that name is a conflict, and
  Bunlet leaves it untouched.
- Repeating Connect on the owned file changes nothing. A file that names a helper inside an older Bunlet app moves to
  the launcher.
- Remove deletes the file only when it holds the exact bytes in the ownership record. An edited copy is a conflict
  and stays in place. Remove leaves the `plugins` folder.
- The deletion goes through the same locked, journaled transaction as every other agent. A removal interrupted after
  the file was deleted finishes on the next Check, Connect or Remove.
- The plugin never forwards tool input or output, replies, transcripts or credentials.

## Out of scope

- Approvals and questions. OpenCode's `permission.asked` and `form.created` events are not observed, so rows never
  wait on them.
- Quota badges and local token statistics.
- `XDG_CONFIG_HOME`, project `.opencode/plugins/` folders and the system plugin folder.
- OpenCode's older plugin form, which exported functions returning `event` and `tool.execute.*` handlers.

## Delivered

- [x] Add `Agent.opencode` and `OpenCodeEventAdapter` in `EventBridge`.
- [x] Add `OpenCodePlugin`, `OpenCodePluginPlanner` and whole-file deletion on removal in `AgentSetup`.
- [x] Wire OpenCode into Settings → Agents, Connection Settings and session row badges.
- [x] Run the generated plugin under Node and Bun against a fictional `ctx` and confirm the events, their order, the
  dropped subagent session and the absent tool input.

## Open work

- [ ] Install OpenCode and verify end to end: Connect, a prompt preview, tool rows, Stop, return to the terminal and
  Remove. The plugin API above comes from a third-party plugin, because OpenCode's plugin reference was unavailable.
- [ ] Find the OpenCode desktop app's bundle identifier and decide whether to return to it on click.
- [ ] Decide whether to show OpenCode's permission prompts as waiting rows. That would need `permission.asked`, without
  answering it.

## Decisions

- **0048. Own a whole OpenCode plugin file and delete it on removal.** OpenCode reads plugins from scripts, not from a
  hooks file. Writing `plugins/bunlet.js` leaves `opencode.json`, which may be JSONC, untouched, and owning the whole
  file makes removal exact. The setup transaction gained one path for this: an owned removal that returns empty
  configuration deletes the file, and only OpenCode may use it. (2026-12-10)
