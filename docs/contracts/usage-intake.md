# Local quota intake

How quota readings reach `UsageStore`, and the rules for sources and freshness.

- The app owns `UsageStore` and every read. The notch only renders. No socket or other process can add a reading.
- There are two sources: `codex-managed`, from the Codex App Server, and `claude-account`, from Claude Code's `get_usage`
  request ([0041](../specs/usage/claude-allowance.md#decisions)).
- `UsageProcess` runs both programs. It bounds the time, the output (1 MB) and each line (256 KB), and the program never
  outlives the exchange. Raw output is never kept or logged.
- Each observation is a complete source snapshot. Absent windows are removed, not merged with earlier readings. Empty,
  malformed or failed readings cannot refresh old percentages. The app stamps the receipt time, because neither source
  gives a measurement time.
- A failed or empty Codex reading keeps the last reading with windows and records the failure for the popup. For Claude,
  only a timeout or a failed start does. The
  [quota badge spec](../specs/notch/allowance-strip.md#last-reading-and-hover-details) covers failed reads and resets.
- Sources expire from storage after 24 hours at the next intake, and the store holds at most 128.
- Codex failures retry after 5, 15, 30, 60, then 120 seconds while Codex is active. A successful read restores 120
  seconds. [Claude allowance](../specs/usage/claude-allowance.md) lists Claude's times. Stop and pause cancel outstanding
  work and retries.
- Reads never start a turn, sign in, read credentials or alter installed configuration.
- Codex uses complete read responses only. Sparse notifications cannot refresh or merge a partial reading. A changed
  reported account replaces the whole snapshot, including absent windows. Without an account identity the reading stays
  unverified. Active sessions share a connection for up to 120 seconds. Notifications trigger full reads, with at
  most one outstanding request and one pending refresh. An account change invalidates the outstanding response.
  [Codex allowance](../specs/usage/codex-allowance.md#decisions) defines when Bunlet clears account data.
