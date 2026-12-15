---
summary: Bunlet stays cheap at idle on a 16 GB M2 MacBook Air. Its budgets are proposed and not yet measured.
---

# Resource efficiency

## How it works

Low idle energy use is a release requirement ([D1](#decisions)).
The event receiver, the reply receiver, and the app's other observers wait for events instead of polling. The inbox and session store have capacity
limits. Codex quota is read only while Codex is relevant, with retries after 5, 15, 30, 60 and 120
seconds and a 120-second loop while active. Claude quota follows the same rule with a 5-minute loop, because each read
starts Claude Code for a moment ([Claude allowance](../usage/claude-allowance.md)). Hidden or sleeping surfaces stop their animation and countdown timers.

[Token activity](../telemetry/statistics.md#decisions) uses file notifications. Visible speed labels refresh from
memory every five seconds. Statistics and the [island strip](session-island.md#decisions) share one Mac reading every two seconds.
Only visible, awake surfaces requesting CPU, GPU or memory keep it running. A speed-only strip needs no Mac sampling.

## Requirements

- With no sessions and no user action, nothing wakes up to check for work. The one exception is a single quota read
  for each of Codex and Claude when agent services start ([Codex allowance](../usage/codex-allowance.md)).
- A static pet pose schedules no animation tick. Optional animation is capped at 30 fps and stops when not visible.
- Reduce Motion shows a stable pose. Low Power Mode should reduce optional motion.
- Queues, image resources and buffers have explicit bounds. Artwork is decoded once.
- Quota reads are shared per agent and account, never repeated per session or surface, and never overlap.
- A failed refresh keeps the last reading or shows unavailable, never a guess. A passed reset is shown
  as described in [quota badges](allowance-strip.md#last-reading-and-hover-details).
- Sleep takes no keep-awake assertion. Wake does not replay history or fire a burst of catch-up requests.
- Lifecycle hooks do no network upload or database scan, and never wait for an approval decision.

## Proposed budgets

These are targets to review against a first measurement, not results.

- Five-minute idle mean CPU below 1% of one core, across the app and its own processes.
- Warm idle memory at most 200 MiB combined.
- No steady growth in memory, queues, threads or descriptors over a 30-minute fixed workload.

## Delivered

- [x] Stop pet animation when hidden and share each provider's quota reads across sessions.
- [x] Make `EventBridgeServer` wait for a connection or a stop request instead of polling every 10 ms.
- [x] Pause optional pet frame playback and working-rabbit breathing when macOS Low Power Mode is enabled.

## Open work

- [ ] Measure five-minute idle CPU and warm memory on the M2 Air in a release build and review the proposed budgets.
- [ ] Profile visible animation, hidden surfaces, active agents, failures and event bursts.
- [ ] Remove any unnecessary idle work found during profiling and repeat the measurement.
- [ ] Repeat the 30-minute fixed workload and check memory, queues, threads and file descriptors for steady growth.

## Decisions

- **D1. Make low idle energy use a release requirement.** The user wants Bunlet to remain practical on an M2 Air with
  16 GB RAM. Prefer bounded event-driven work to frequent polling and measure every process on that Mac. (2026-10-30)
