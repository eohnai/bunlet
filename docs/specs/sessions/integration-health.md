---
summary: Settings shows connection status, recovery guidance and the evidence behind each agent’s status.
---

# Agent health and monitoring

## Behavior

Settings → Agents shows the same status for Codex, Claude Code, Grok Build (Cursor), Antigravity and OpenCode.
Selecting a row shows recovery steps, the last event time and separate diagnostics for setup and delivery.

| Status | What it means |
| --- | --- |
| Disabled | The agent’s monitoring switch is off. |
| Checking setup… | A lifecycle check or change is in progress, or the receiver is starting. |
| Not installed | Bunlet could not find the agent runtime in its search locations. The grey indicator is neutral and raises no warning. |
| Unavailable | The Bunlet launcher or event receiver is unavailable. |
| Needs attention | Setup is missing, conflicts with the saved record, needs recovery or is blocked by policy. |
| Approval required | Codex reports an untrusted or modified Bunlet lifecycle hook. Review the commands in Codex Settings → Hooks or CLI `/hooks`. |
| Awaiting activity | Setup checks passed and the receiver is listening. Send a prompt to verify delivery. |
| Connected | The receiver has accepted an event for this agent since launch, resuming monitoring or the last detected setup block. |

Codex checks all seven lifecycle events against the launcher command and source file using `hooks/list`.
An incomplete list or disabled entry needs attention. Unsupported trust checks remain unverified.
Claude checks user-level hook restrictions. Workspace trust may still prevent delivery.
Antigravity checks the named `bunlet` hook’s enabled flag. Cursor checks owned hook entries. The OpenCode probe recognizes the plugin marker.
Setup compares the full plugin with the ownership record before removal. These checks cannot attest to runtime loading or project-specific permissions.

While monitoring is on, Bunlet samples file metadata about every 20 seconds. A change to the configuration,
ownership record, launcher, located runtime or Codex trust settings triggers a read-only check. Busy operations
take precedence. Manual **Check** is available immediately. The last delivery time stays visible through recovery.

After a connection has delivered an event, a detected block shows an eight-second banner that opens Agents.
The banner leaves keyboard focus alone and stays quiet after five minutes of inactivity or while Follow macOS Focus reports an active Focus.
Bunlet remembers one flag per agent across launches to avoid repeated warnings. Another delivery after
recovery enables a future warning. Pausing disarms it. The warning clears when the block clears.

## Requirements

- A running receiver or a successful helper run is not proof of delivery. Delivery is shown only after an event reaches
  the app.
- An empty session list or a quiet period is not reported as a broken integration.
- Delivery times come from the inbox, so they survive a session ending or leaving the list.
- Probes never change configuration, run the helper or show file contents. Diagnostics contain no prompts, tool input,
  transcripts or credentials.
- Opening Connection Settings or selecting an agent does not start a probe. Check runs during setup, on request and after relevant file changes.

## Out of scope

- Installing and removing hooks: [codex-setup](codex-setup.md), [claude-setup](claude-setup.md).
- Whether Claude's limits can be read: [usage/claude-allowance](../usage/claude-allowance.md).
- Whether replies to the agent are possible: lifecycle hooks do not prove it.

## Decisions

- **Recognize the shipping CLI banners.** Normalize `opencode vX.Y.Z` and retain the Grok name on its version
  to distinguish it from dated Cursor builds. Ignore build comments. A version match alone never proves delivery.

- **Respect quiet time across agents.** Connection warnings use the same inactivity and Focus checks as session alerts. A suppressed warning is consumed so it cannot interrupt later. Settings still shows the issue.

- Check cancellation on the main actor before refreshing. A queued refresh can outlive its watcher.

- **Show missing runtimes in grey.** Users may only install some agents. Reserve red for a failed receiver or launcher.
  Setup names the installed hooks or plugin, while the connection row reports actual delivery. (2026-12-15)

- **Use one status vocabulary and keep agent-specific evidence.** A matching installation can still be blocked.
  Only explicit trust evidence warrants an approval warning. Idle time cannot distinguish quiet work from lost delivery. (2026-12-15)
- **Recheck changes without granting trust.** Metadata checks cover atomic file replacement and avoid repeatedly
  launching agent processes when files are unchanged. The agent owns permission decisions. (2026-12-15)

## Open work

- [ ] Start and stop the real bridge and check its receiver status on screen.
- [ ] Deliver a real event and check the last-delivery time updates independently of a manual Check.
- [ ] Check the version probe under sustained parallel load. A timeout should leave setup and delivery evidence intact.

See [event bridge decisions](observation-bridge.md#decisions) for lifecycle hooks and
[pane navigation decisions](pane-navigation.md#decisions) for why navigation and integration health are independent.

## Monitoring controls

`ProviderMonitoringModel` saves one on or off choice per agent. Turning an agent off pauses it: its sessions leave the
list, because they can no longer update ([0035](session-state.md#decisions)), and its
quota reads stop at once. Events from a paused agent are dropped before they reach the session store. Other agents
keep running.

Turning an agent back on sets fresh receipt cutoffs, so queued events from before the pause or before sleep cannot
restore a session. Resuming never implies working, completion, approval or a resolved request.

Disconnect pauses first, then removes owned hooks after its own confirmation. An uncertain or partial removal stays
paused and needs an explicit Check. Opening Settings only reads state. It never runs Check, changes hooks or starts
monitoring.

## Monitoring controls requirements

- A saved choice per agent wins over the default. A failed or malformed preference write fails closed.
- A quota read that is still running when its agent is turned off is cancelled, and its result is dropped.

## Monitoring controls open work

- [ ] Pause one of two active agents and confirm the other keeps updating. Resume monitoring and check stale sessions stay hidden.
- [ ] Check cancellation and queued delivery across pause, sleep and clock changes.
- [ ] Simulate a failed preference write and check monitoring fails closed.
- [ ] Check Disconnect with a missing CLI, partial removal, conflicts and journal recovery.

## Monitoring controls decisions

- **0023. Start with agents on and connect absent hooks at launch.** First-time setup should work without a manual
  Connect. Saved choices and provider trust still apply, and unsafe or conflicting entries stay untouched. (2026-11-16)
- **0029. Let agent switches start setup and wait for a missing desktop runtime.** A launch-only check misses a runtime
  installed later. A second Connect prompt after turning the agent on added another step. (2026-11-24)
