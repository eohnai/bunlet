---
summary: Bunlet stays cheap at idle on a 16 GB M2 MacBook Air. Its budgets are proposed and not yet measured.
---

# Resource efficiency

## Behavior

Low idle energy use is a release requirement ([D1](#decisions)).
The event receiver blocks until a connection or a stop request arrives. The reply receiver uses dispatch sources.
The inbox and session store limit queued work. While monitoring is on, the
[connection watcher](../sessions/integration-health.md) checks file metadata about every 20 seconds.
It requests a new probe when that metadata changes.

[Codex](../usage/codex-allowance.md) shares a connection for up to 120 seconds while active.
[Claude Code](../usage/claude-allowance.md) and [Antigravity](../usage/antigravity-allowance.md) normally refresh every five minutes.
A reset can bring the next read forward. Each provider has its own retry schedule.

[Token activity](../telemetry/statistics.md#decisions) uses file notifications. Visible speed labels refresh from
memory every five seconds. Statistics and [System](system-graphs.md#decisions) share one Mac reading every two seconds.
Only visible, awake surfaces requesting CPU, GPU or memory keep it running. [Sessions](session-island.md#decisions) never requests Mac samples.

## Requirements

- Each enabled quota provider gets one startup read. Repeated quota reads require an active session.
  A manual Claude check can also request a reading.
- Static poses need no animation timer. Hidden or sleeping pets stop playback.
  During a drag, the desktop pet follows the pointer at 60 Hz until release.
- Reduce Motion and Low Power Mode stop pet frame playback and the working rabbit's breathing animation.
- Queues, image resources and buffers have explicit bounds. Artwork is decoded once.
- Quota reads are shared per agent and account, never repeated per session or surface, and never overlap.
- A failed refresh keeps the last reading or shows unavailable, never a guess. A passed reset is shown
  as described in [quota badges](allowance-strip.md#last-reading).
- Sleep takes no keep-awake assertion. Wake does not replay history or fire a burst of catch-up requests.
- Lifecycle hooks do no network upload or database scan, and never wait for an approval decision.

## Proposed budgets

These are targets to review against a first measurement, not results.

- Five-minute idle mean CPU below 1% of one core, across the app and its own processes.
- Warm idle memory at most 200 MiB combined.
- No steady growth in memory, queues, threads or descriptors over a 30-minute fixed workload.

## Open work

### Verification

- [ ] Measure five-minute idle CPU and warm memory on the M2 Air in a release build and review the proposed budgets.
- [ ] Profile visible animation, hidden surfaces, active agents, failures and event bursts.
- [ ] Repeat the 30-minute fixed workload and check memory, queues, threads and file descriptors for steady growth.

### Implementation

- [ ] Remove any unnecessary idle work found during profiling and repeat the measurement.

## Decisions

- **D1. Make low idle energy use a release requirement.** The user wants Bunlet to remain practical on an M2 Air with
  16 GB RAM. Prefer bounded event-driven work to frequent polling and measure every process on that Mac. (2026-10-30)
