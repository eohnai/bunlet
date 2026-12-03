---
summary: Settings → Statistics shows daily token totals from Claude Code responses observed through the status line.
---

# Token statistics

## How it works

Claude Code 2.1.251 or later can report tokens for its main conversation through the
[quota wrapper](../usage/claude-allowance.md). With forwarding connected, Bunlet adds the latest response's
input, cache writes, cache reads, and output to the local day it received the reading. The per-session API request
counter distinguishes a new response from a redraw. Readings with no quota windows can still contribute tokens.

Bunlet counts positive readings with a new request counter. It skips missing or invalid fields, compaction
placeholders and repeated counters. Claude Code restarts the counter when a session is resumed, so a lower counter
counts once 10 seconds have passed since the last counted response. Sooner, it is treated as a late update and skipped.

These are not counted: responses whose status-line update was skipped, subagent requests, a resumed session's response
whose counter equals the last one counted, sessions that run no status line, and periods when Bunlet isn't receiving it.
Another app can replace Bunlet's status-line entry, which stops counting until it is connected again
([0031](../../decisions/0031-recover-a-replaced-claude-status-line.md)). Codex supplies no token counts.

**Settings → Statistics** shows Claude Code tokens for today, the last 7 days, and the last 30 days, and a bar
chart for the last 14 days. Summary periods with no token observations show a dash. When **Display → Today's
tokens** is on, the island's top row shows today's total once there is a count.
Clicking it opens this page.

Bunlet keeps daily totals in preferences for 90 days. It remembers request counters for up to 256 recent
sessions for up to 90 days. Reset clears daily totals and keeps the tracked counters to prevent redraws from
re-adding a response. An upgrade keeps existing daily totals as recorded. The first usable request counter for
a tracked session from the old ledger is saved without adding tokens, since that response may already be
represented in the historical totals.

## Requirements

- Token counts and allowance percentages come from separate fields.
- Totals contain counts only. Bunlet reads no transcripts for statistics.

## Open work

- A background collector, local SQLite history, and skill-run telemetry are proposed
  ([D2](../../DECISIONS.md#d2-collect-and-inspect-telemetry-locally-with-an-optional-background-process)).

## Decisions

[0025](../../decisions/0025-adopt-more-reference-behavior.md),
[0039](../../decisions/0039-count-observed-claude-responses.md).
