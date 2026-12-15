---
summary: Settings shows connection status, recovery guidance and the evidence behind each agent’s status.
---

# Report integration health

## How it works

Settings → Agents shows the same status for Codex, Claude Code, Cursor, Antigravity and OpenCode.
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
Antigravity checks the named `bunlet` hook’s enabled flag. Cursor checks owned hook entries and OpenCode checks
the owned plugin’s bytes. These checks cannot attest to runtime loading or project-specific permissions.

While monitoring is on, Bunlet samples file metadata about every 20 seconds. A change to the configuration,
ownership record, launcher, located runtime or Codex trust settings triggers a read-only check. Busy operations
take precedence. Manual **Check** is available immediately. The last delivery time stays visible through recovery.

After a connection has delivered an event, a detected block shows an eight-second banner that opens Agents.
The banner leaves keyboard focus alone and stays quiet after five minutes of inactivity.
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

- Check cancellation on the main actor before refreshing. A queued refresh can outlive its watcher.

- **Show missing runtimes in grey.** Users may only install some agents. Reserve red for a failed receiver or launcher.
  Setup names the installed hooks or plugin, while the connection row reports actual delivery. (2026-12-15)

- **Use one status vocabulary and keep agent-specific evidence.** A matching installation can still be blocked.
  Only explicit trust evidence warrants an approval warning. Idle time cannot distinguish quiet work from lost delivery. (2026-12-15)
- **Recheck changes without granting trust.** Metadata checks cover atomic file replacement and avoid repeatedly
  launching agent processes when files are unchanged. The agent owns permission decisions. (2026-12-15)

## Delivered

- [x] Show each agent's version, hook configuration, helper, receiver and last delivery separately.

## Open work

- [ ] Start and stop the real bridge and check its receiver status on screen.
- [ ] Deliver a real event and check the last-delivery time updates independently of a manual Check.
- `versionProbeBoundsItsProcessAndOutput` sometimes times out when the full suite runs in parallel.

See [event bridge decisions](observation-bridge.md#decisions) for lifecycle hooks and
[pane navigation decisions](pane-navigation.md#decisions) for why navigation and integration health are independent.
