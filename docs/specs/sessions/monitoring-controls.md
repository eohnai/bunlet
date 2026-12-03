---
summary: Each agent has its own switch that pauses or resumes monitoring without losing pending requests.
---

# Per-agent monitoring

## How it works

`ProviderMonitoringModel` saves one on or off choice per agent. Turning an agent off pauses it: its sessions leave the
list, because they can no longer update ([0035](../../decisions/0035-remove-the-unknown-session-state.md)), and its
quota reads stop at once. Events from a paused agent are dropped before they reach the session store. Other agents
keep running.

Turning an agent back on sets fresh receipt cutoffs, so queued events from before the pause or before sleep cannot
restore a session. Resuming never implies working, completion, approval or a resolved request.

Disconnect pauses first, then removes owned hooks after its own confirmation. An uncertain or partial removal stays
paused and needs an explicit Check. Opening Settings only reads state. It never runs Check, changes hooks or starts
monitoring.

## Requirements

- A saved choice per agent wins over the default. A failed or malformed preference write fails closed.
- A quota read that is still running when its agent is turned off is cancelled, and its result is dropped.

## Delivered

- [x] Pause and resume monitoring per agent and discard events queued before the pause.

## Open work

- [ ] Pause one of two active agents and confirm the other keeps updating. Resume monitoring and check stale sessions stay hidden.
- [ ] Check cancellation and queued delivery across pause, sleep and clock changes.
- [ ] Simulate a failed preference write and check monitoring fails closed.
- [ ] Check Disconnect with a missing CLI, partial removal, conflicts and journal recovery.

## Decisions

[0023](../../decisions/0023-connect-agents-automatically.md),
[0029](../../decisions/0029-automate-desktop-agent-setup.md).
