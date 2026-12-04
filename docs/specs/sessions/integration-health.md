---
summary: Settings shows version, hook configuration, helper, receiver and last delivery as separate evidence per agent.
---

# Report integration health

## How it works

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

## Delivered

- [x] Show each agent's version, hook configuration, helper, receiver and last delivery separately.

## Open work

- [ ] Start and stop the real bridge and check its receiver status on screen.
- [ ] Deliver a real event and check the last-delivery time updates independently of a manual Check.
- `versionProbeBoundsItsProcessAndOutput` sometimes times out when the full suite runs in parallel.

See [event bridge decisions](observation-bridge.md#decisions) for lifecycle hooks and
[pane navigation decisions](pane-navigation.md#decisions) for why navigation and integration health are independent.
