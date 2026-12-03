# 0039: Count observed Claude responses

- Status: accepted
- Date: 2026-11-30
- Amends: [0025, item 6](0025-adopt-more-reference-behavior.md#decision)

## Context

Claude's status line reports counts from its latest API response. Subtracting successive readings lost tokens,
including when distinct responses reported identical counts. The status line can also redraw without a new
response. [Context window fields](https://code.claude.com/docs/en/statusline#context-window-fields),
[prompt cache fields](https://code.claude.com/docs/en/statusline#prompt-cache-fields).

## Decision

Pair `context_window.current_usage` with `prompt_cache.requests` to count each observed main-conversation
response once per session. Add fresh input, cache reads, cache writes, and output. Persist the last accepted
request counter with the daily ledger. Older records keep their totals, and a previously tracked session uses
its first counter to establish a starting point without risking a duplicate.

Claude Code 2.1.332 keeps the counter in memory, so resuming a session restarts it with the same session ID. The
documentation does not say so; this comes from the installed program. A lower counter therefore starts a new count
when at least 10 seconds have passed since the last counted response. A lower counter sooner than that is a late
status-line run.

Using token values as an identifier would confuse two requests with identical counts. Transcript collection
would expand data access beyond [0019](0019-show-prompt-and-reply-previews.md). The status line supplies both
the token breakdown and a request counter through the existing forwarding connection.

## Consequences

Statistics cover the main-conversation responses Bunlet observes. The counter lets Bunlet skip redraws, but
cannot recover token counts for unobserved responses. The [statistics spec](../specs/telemetry/statistics.md)
describes retention, Reset, and how missing coverage appears.
