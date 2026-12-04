---
summary: Bunlet has an accepted direction for optional, local skill-run history. Collector design and implementation are pending.
---

# Local skill history

Bunlet has no skill-run collector today. [Token statistics](statistics.md) has its own opt-in counting path.

The accepted direction is one native app and one optional collector, shipped together. The collector would keep
gathering skill-run events when the UI closes and store bounded, deduplicated history in local SQLite. The first pilots
are next-task, debug-issue and checkpoint in agent-skills. Keep history on the Mac. Usage refresh and local replies
retain their current owners. Pet-only use requires no collector.

Installation needs its own review. Measure the collector as well as the app against the
[resource requirements](../notch/resource-efficiency.md).

## Tasks

- [ ] Review collector registration and lifecycle, IPC, event schema, retention limits and the three skill pilots before approving implementation.

## Decisions

- **D2. Use an optional local collector with bounded, deduplicated SQLite history.** In-app collection stops when the
  app closes. A local collector meets that need without hosted ingestion. Pet-only use stays independent. (2026-10-30)
