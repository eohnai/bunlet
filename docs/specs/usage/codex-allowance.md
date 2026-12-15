---
summary: Bunlet reads Codex's 5-hour and weekly limits from the read-only App Server while a Codex session is active.
---

# Codex allowance

## How it works

`PetAppController` owns the shared `UsageStore`. When agent services start and Codex is on, `AgentUsageController`
starts the Codex App Server once and asks for its rate limits through the read-only quota request. So the badge shows
even when a Codex session is open but quiet. This startup read ends after the first response.

Active Codex sessions share one connection for up to 120 seconds. Bunlet requests a full snapshot on connection and
again on `account/rateLimits/updated` or `account/updated`. Notifications received during a request queue one more
read. Only a response with the expected request ID supplies limits. When the interval ends, Bunlet reconnects if a
session is still active. Failures retry after 5, 15, 30, 60 and 120 seconds. Pausing Codex or ending the last active
session stops the listener. The notch only renders store snapshots.

An explicit null `authMode` clears the badge's values and ends the exchange. An authenticated account update clears
the previous windows and discards any outstanding reply before reading again. The same owner's
`workspaceRoutingReady` notification and updates without `authMode` refresh in place. Changes the server does not
announce become visible at the next successful read.

The store keeps each reading whole: agent, window ID and duration, used percent, reset time, account confidence,
receipt time and source. A window of 300 minutes is the 5-hour window and 10,080 minutes is the weekly window. Other
durations keep their own labels.

## Requirements

- Reads never start a thread or turn, and never send login, logout, credit or email requests.
- Only one read runs at a time. A session that becomes active cancels the start read.
- The App Server process has a bounded lifetime, output size and frame size. Cancelling stops only the process Bunlet
  started.
- Either window can be missing on its own. A missing window shows unavailable, never a made-up number.
- A failed read keeps the last good reading in the [quota cache](../notch/allowance-strip.md#last-reading-and-hover-details).
- Several sessions never duplicate an allowance.
- Quota has its own store and transport. It never adds account data to session events.

## Out of scope

- Showing the badges: [allowance-strip](../notch/allowance-strip.md).
- Private endpoints, credentials and token-based estimates ([0007](#decisions)).

## Delivered

- [x] Read limits from the Codex App Server at startup and refresh them while a Codex session is active.
- [x] Clear the previous account's quota when a reading reports a different account or sign-out.
- [x] Refresh from a full snapshot when the App Server announces a quota or account change.

## Open work

- [ ] Check account switches between signed-in accounts and rate-limit changes from another client against a live server.

## Decisions

- **Read Codex limits once at start, without a session.** A Codex session that is open and quiet sends no event after
  Bunlet starts, so its badge stayed hidden. Keeping the last reading on disk across restarts, for every agent, was
  considered and dropped by the user. The cost is one short App Server process each time agent services start.
  (2026-11-28)
- **0007. Read limits from Codex App Server and, originally, Claude's status line.** Private endpoints add credential
  handling, and token counts cannot establish limits. Keep Claude readings account-unverified without supported
  identity. Claude's source was [replaced 2026-12-03](claude-allowance.md#decisions). (2026-10-22)
- **D5. Use one `ObservationLoop` around `withObservationTracking` outside views.** Polling must follow sessions even
  if the UI is hidden. This keeps the store API intact on macOS 14 and observes the final value from each main-actor
  turn. (2026-10-31)
- **Clear quota on account change or sign-out.** A previous account's numbers must never show as the current
  account's. `UsageStore` drops the previous windows when any provider reports `.signedOut`, `.unsupportedAccount` or
  a changed non-nil `accountID`. (2026-12-11)
- **Listen during the active refresh interval.** A one-shot read usually finishes before notifications arrive. Keeping
  that process open until the next scheduled refresh lets Bunlet react sooner without a second listener. Reconnecting
  bounds the process lifetime and catches changes without a notification. Account notifications can lack an ID, so
  Bunlet clears potentially stale limits before it requests a replacement. (2026-12-15)
