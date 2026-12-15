---
summary: The open island shows remaining quota for Codex and Claude Code. Hover over a badge for all reported limits.
---

# Quota badges

The open island shows one badge for Codex and one for Claude Code when their limits are enabled in Display settings.
Each appears while the agent has a listed, non-ended session or a cached reading. Sessions share their agent's badge.
Cursor, Antigravity and OpenCode report no quota. See how Bunlet reads [Codex limits](../usage/codex-allowance.md) and
[Claude limits](../usage/claude-allowance.md).

## Reading a badge

A badge such as `5h 96% 3h45m` shows the 5-hour allowance and time until reset. It uses the weekly window if the
5-hour window is missing. For Codex, a single matching `codex/` bucket takes precedence. If the choice is ambiguous
or neither window exists, the badge shows `5h unavailable` in gray.

Bunlet stores the reported percentage used. By default the badge shows how much remains, rounding down to avoid
overstating the allowance. Clicking any quota badge switches between percent left and percent used for all badges,
updating the same Display setting. The color follows percent remaining. It is green above 50%, yellow from 20% through 50%, and red below 20%.

The countdown updates every 30 seconds while the panel is open. Two full badges fit beside a 179-point notch on a
1470-point screen. As space narrows, the badges drop the countdown first, then the window label. A dash marks missing
data in either compact layout. If two badges still do not fit, Bunlet shows one and clips it to the available width. Today's token count sits on the other side of the notch with the panel buttons.
[Island dimensions](session-island.md#decisions) and [logo sources](../../../Sources/BunletApp/Resources/Logos/SOURCES.md).

## Last reading and hover details

Bunlet keeps the newest reading with quota windows and its usual color after an empty or failed refresh. For Claude it
does so only after a timeout or a failed start. Any other failure clears the number, so a reading that Claude can no
longer confirm does not look current.

When a Codex limit resets, the badge assumes 100% remains and drops the countdown until the next reading. Usage elsewhere
can make that figure too high. When a Claude limit resets, the badge drops it and shows the weekly limit, or
`5h unavailable` if that has passed too ([0041](../usage/claude-allowance.md#decisions)).
The cache lives in memory and retains each provider's newest successful reading until Bunlet quits, unless cleared by
sign-out, an unsupported account, an account change, or a non-brief Claude failure.

Hover highlights clickable quota badges and opens a warm translucent popover (solid under Reduce Transparency)
immediately without taking keyboard focus. The native tooltip delay made it hard to tell whether hovering worked. The
popover shows every reported window, its remaining allowance and reset time, the age of the reading, and any reported
failure, including a failed first read. It also identifies unverified accounts. An agent that is not installed shows a
badge only while it has a listed session.

## Open work

- [ ] Narrow the panel and check both compact badge layouts and the token count on screen.
- [ ] Close the last session for a provider and check the badge against its cached reading.
- [ ] Observe a reset and check the badge against the provider-specific reset rules above.
- [ ] Click a quota badge on screen and verify it switches percent left/used in sync with Display settings.

## Decisions

- **D6. Show remaining allowance by default.** Percent used follows the source format but leaves the subtraction to
  the user. Keep the source's used value and round the displayed remainder down. (2026-10-31)
- **Remove native tooltips.** The user found the delay confusing and chose to keep the badge alone after trying
  the hover details. (2026-11-02, replaced 2026-11-12 by 0018)
- **Show a badge only while the provider has an observed active session.** A retained ended or Unknown session did
  not establish active use. ^[inferred] (2026-11-02, replaced 2026-11-28 by 0036)
- **0018. Use an immediate custom popover for hover details.** The popup shows the
  provider's windows and reset times without the native tooltip delay. (2026-11-12)
- **0036. Keep the last quota reading visible across quiet periods.** The user found a stale label after five
  minutes ambiguous and wanted the last reading to stay visible. [0041](../usage/claude-allowance.md#decisions)
  narrows which Claude failures and resets can retain a reading. (2026-11-28)
- **Retain each provider's newest successful reading in memory until Bunlet quits.** The previous 24-hour
  cross-provider sweep could unpredictably drop a quiet provider's last reading whenever another provider reported,
  causing badges to vanish mid-session. Memory holds at most one entry per provider, so keeping the newest reading
  until quit is bounded and predictable; sign-out, unsupported accounts, account changes, and non-brief Claude
  failures still clear stale windows immediately. (2026-12-11)

## Quota readings

- The app owns `UsageStore` and every read. The notch only renders. No socket or other process can add a reading.
- There are two sources: `codex-managed`, from the Codex App Server, and `claude-account`, from Claude Code's `get_usage`
  request ([0041](../usage/claude-allowance.md#decisions)).
- `UsageProcess` runs both programs. It bounds the time, the output (1 MB) and each line (256 KB), and the program never
  outlives the exchange. Raw output is never kept or logged.
- Each observation is a complete source snapshot. Absent windows are removed, not merged with earlier readings. Empty,
  malformed or failed readings cannot refresh old percentages. The app stamps the receipt time, because neither source
  gives a measurement time.
- A failed or empty Codex reading keeps the last reading with windows and records the failure for the popup. For Claude,
  only a timeout or a failed start does. The
  [quota badge spec](#last-reading-and-hover-details) covers failed reads and resets.
- The store keeps up to 128 readings in memory until Bunlet quits. Sign-out, an account change or an unsupported
  account clears the previous reading. Older readings cannot replace newer ones.
- Codex failures retry after 5, 15, 30, 60, then 120 seconds while Codex is active. A successful read restores 120
  seconds. [Claude allowance](../usage/claude-allowance.md) lists Claude's times. Stop and pause cancel outstanding
  work and retries.
- Reads never start a turn, sign in, read credentials or alter installed configuration.
- Codex uses complete read responses only. Sparse notifications cannot refresh or merge a partial reading. A changed
  reported account replaces the whole snapshot, including absent windows. Without an account identity the reading stays
  unverified. Active sessions share a connection for up to 120 seconds. Notifications trigger full reads, with at
  most one outstanding request and one pending refresh. An account change invalidates the outstanding response.
  [Codex allowance](../usage/codex-allowance.md#decisions) defines when Bunlet clears account data.
