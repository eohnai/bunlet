---
summary: Sessions shows optional quota bars and elapsed time. Click a badge to switch between percent left and used.
---

# Quota badges

The [Sessions page](session-island.md#decisions) has one optional badge per agent. [Codex](../usage/codex-allowance.md) and
[Claude Code](../usage/claude-allowance.md) appear while the agent has a listed, non-ended session or a cached
reading. Antigravity needs a reported limit. Cursor and OpenCode have no quota badges. All sessions for one agent
share a badge. The row starts 16 points from the leading edge in Sessions and the Settings preview.

## Reading a badge

Each badge shows the agent and its percentage. Hover for the window and reset time. The default window is five hours. It uses the weekly window if the
5-hour window is missing. For Codex, a single matching `codex/` bucket takes precedence. If the choice is ambiguous
or neither window exists, the badge shows a dash. Antigravity has separate Gemini and Claude/GPT
budgets. The badge shows the group with the least left in the selected window.

Bunlet stores the reported percentage used. By default the badge shows how much remains, rounding down to avoid
overstating the allowance. Clicking any quota badge switches between percent left and percent used for all badges,
updating the same Display setting. The color follows percent remaining. It stays neutral above 50%, turns amber from 20% through 50%, and turns red below 20%.

The optional thin bar fills as the agent consumes quota. A vertical mark shows how much of the window has elapsed.
When the fill passes the mark, usage is ahead of an even pace. A missing or inconsistent reset time hides the mark.
Missing readings have no bar. A shared clock updates the reset time and marker on Sessions.

[Island dimensions](session-island.md#decisions) and [logo sources](../../../Sources/BunletApp/Resources/Logos/SOURCES.md).

## Last reading

The cache keeps one reading per provider until Bunlet quits. Signing out, switching accounts or reporting an
unsupported account clears the previous windows. Codex keeps the last valid reading after other failed or empty reads.
Claude and Antigravity keep it only after a timeout or an unavailable process.

When a Codex limit resets, the badge assumes 100% remains and drops the countdown until the next reading. Usage elsewhere
can make that figure too high. When a Claude limit resets, the badge drops it and shows the weekly limit, or
a dash if that has passed too ([0041](../usage/claude-allowance.md#decisions)).
Antigravity also hides expired windows until the next reading.

## Open work

- [ ] Narrow the panel and check the compact quota badges on screen.
- [ ] Close the last session for a provider and check the badge against its cached reading.
- [ ] Observe a reset and check the badge against the provider-specific reset rules above.
- [ ] Click a quota badge on screen and verify it switches percent left/used in sync with Display settings.

## Decisions

- **Align badges with the session list.** The 16-point inset keeps the row's starting position fixed as agents appear
  or disappear. This replaces the centered layout. (2026-12-28)
- **Reserve color for low allowance.** A two-point track and short time marker keep the numbers prominent.
  Native tooltips show reset details. (2026-12-28)

- **Compare usage with time in the activity bar.** Always fill from zero used so the elapsed-time mark has
  the same meaning when the user switches the numeric display. The shared row
  keeps quota visible without adding height or duplicating the metrics in an overview. (2026-12-15)
- **Keep account matching internal.** A missing account ID is common for these readings. Showing it beside
  every otherwise useful reading suggests a sign-in problem the user cannot fix. Retain genuine sign-in and
  account-change failures. (2026-12-15)

- **Keep the session list unobstructed.** The usage fill and elapsed-time mark show pace directly.
  Hover shows a brief native tooltip without opening a detail panel. This supersedes 0018. (2026-12-15)

- **D6. Show remaining allowance by default.** Percent used follows the source format but leaves the subtraction to
  the user. Keep the source's used value and round the displayed remainder down. (2026-10-31)
- **0036. Keep the last quota reading visible across quiet periods.** The user found a stale label after five
  minutes ambiguous and wanted the last reading to stay visible. [0041](../usage/claude-allowance.md#decisions)
  narrows which Claude failures and resets can retain a reading. (2026-11-28)
- **Keep the latest reading until quit.** A 24-hour sweep could remove one provider's badge when another
  provider refreshed. Keeping one reading per provider bounds storage without that sweep. (2026-12-11)

## Quota readings

- The app owns `UsageStore` and every read. The notch only renders. No socket or other process can add a reading.
- The app reads `codex-managed` through Codex App Server, `claude-account` through [Claude Code](../usage/claude-allowance.md#decisions)
  and `agy-usage` through the [Antigravity CLI](../usage/antigravity-allowance.md#decisions).
- `UsageProcess` runs all three programs. It bounds time, output (1 MB) and streaming lines (256 KB), and the program never
  outlives the exchange. Raw output is never kept or logged.
- Each observation is a complete source snapshot. Absent windows are removed, not merged with earlier readings. Empty,
  malformed or failed readings cannot refresh old percentages. The app stamps the receipt time, because these sources give no measurement time.
- A failed or empty Codex reading keeps the last reading with windows and records the failure. For Claude and Antigravity,
  only a timeout or an unavailable process does. The
  [quota badge spec](#last-reading) covers failed reads and resets.
- The store keeps up to 128 readings in memory. Quitting clears the store.
- Codex failures retry after 5, 15, 30, 60, then 120 seconds while Codex is active. A successful read restores 120
  seconds. [Claude allowance](../usage/claude-allowance.md) lists the delays for Claude and Antigravity. Stop and pause cancel outstanding
  work and retries.
- Reads never start a turn, sign in, read credentials or alter installed configuration.
- Codex uses complete read responses only. Sparse notifications cannot refresh or merge a partial reading. A changed
  reported account replaces the whole snapshot, including absent windows. Without an account identity the reading stays
  unverified. Active sessions share a connection for up to 120 seconds. Notifications trigger full reads, with at
  most one outstanding request and one pending refresh. An account change invalidates the outstanding response.
  [Codex allowance](../usage/codex-allowance.md#decisions) defines when Bunlet clears account data.
