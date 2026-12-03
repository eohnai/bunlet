---
summary: Settings → Statistics shows daily Claude Code token totals from the status line. The counting is known to undercount.
---

# Token statistics

## How it works

When an accepted Claude status-line reading contains `context_window` input and output totals, Bunlet sends it to
`TokenLedger` even if quota windows are missing. The ledger adds the growth since that session's previous reading to
the local calendar day it was received. Daily totals are kept in preferences for 90 days. The
[quota wrapper](../usage/claude-allowance.md) supplies the readings ([0025](../../decisions/0025-adopt-more-reference-behavior.md)).

**Settings → Statistics** shows Claude Code tokens for today, the last 7 days and the last 30 days, a bar chart of the
last 14 days, and a Reset button. Reset clears the daily totals and keeps each tracked session's baseline so later
readings add only new growth. When **Display → Today's tokens** is on, the island's top row shows today's total.
Clicking it opens this page.

## Requirements

- Tokens are never inferred from quota percentages, and quota is never estimated from tokens.
- Missing coverage stays missing, never zero.
- Totals contain counts only, no prompts, commands or transcript text.

## Open work

- **The totals undercount.** Claude documents `context_window` totals as counts from the most recent API response, not
  running session totals, so subtracting one reading from the next misses tokens. Codex reports no token totals through
  hooks or the App Server, so Codex shows none.
- Accepted and partly built: count both agents' tokens from their local transcripts, behind a switch that is off by
  default ([0040](../../decisions/0040-count-tokens-from-local-transcripts.md)). `TranscriptTokenCounter` reads the files
  and saves daily totals. Nothing in the app creates it yet, so Bunlet opens no transcript. The switch, the folder
  watching and the Statistics page remain. It then replaces the status line as the source.
- Proposed but not planned: a background collector that keeps observing with the app closed, local SQLite history,
  and skill-run telemetry ([D2](../../DECISIONS.md#d2-collect-and-inspect-telemetry-locally-with-an-optional-background-process)).

## Decisions

[0025](../../decisions/0025-adopt-more-reference-behavior.md),
[D2](../../DECISIONS.md#d2-collect-and-inspect-telemetry-locally-with-an-optional-background-process).
