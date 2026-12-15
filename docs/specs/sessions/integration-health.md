---
summary: Settings shows version, hook configuration, helper, receiver and last delivery as separate evidence per agent.
---

# Agent health and monitoring

## Behavior

For the selected agent, Settings → Agents → Connection Settings shows separate values: the agent's version, whether Bunlet's hooks are
installed and match its record, whether the hook launcher is usable, the receiver's state and the time of the last
delivered event. There is no single connected flag. **Check** runs bounded, read-only probes for version, configuration
and helper. Receiver and delivery values come from the running app, so a probe never overwrites them.

## Requirements

- A running receiver or a successful helper run is not proof of delivery. Delivery is shown only after an event reaches
  the app.
- An empty session list or a quiet period is not reported as a broken integration.
- Delivery times come from the inbox, so they survive a session ending or leaving the list.
- Probes never change configuration, run the helper or show file contents. Diagnostics contain no prompts, tool input,
  transcripts or credentials.
- Opening Connection Settings or selecting an agent does not start a probe. Check runs on request and during setup.

## Out of scope

- Installing and removing hooks: [codex-setup](codex-setup.md), [claude-setup](claude-setup.md).
- Whether Claude's limits can be read: [usage/claude-allowance](../usage/claude-allowance.md).
- Whether replies to the agent are possible: lifecycle hooks do not prove it.

## Open work

- [ ] Start and stop the real bridge and check its receiver status on screen.
- [ ] Deliver a real event and check the last-delivery time updates independently of a manual Check.
- `versionProbeBoundsItsProcessAndOutput` sometimes times out when the full suite runs in parallel.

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
