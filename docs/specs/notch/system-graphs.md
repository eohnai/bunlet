# System graphs

Check whether a CPU, GPU or RAM spike lasted a few seconds or the whole minute.

## Behavior

The [System page](island-pages.md#system-page) shows aligned CPU, GPU and RAM graphs.
Labels and current values sit on the left. A dot marks the newest reading.
Use the same 0 to 100% scale and time axis for all rows. Label the ends "60 s ago" and "Now".
Use tabular digits. Keep units beside their values. At narrow widths, place secondary values below the percentages.

Use the [shared sampler](../telemetry/statistics.md#decisions) every two seconds.
Sample from launch until quit, including while the island is closed, so the page opens with the last minute.
Keep at most 31 timestamped samples in memory. Plot elapsed time, leaving unsampled time blank.
Leave a gap for each missing value. A measured zero belongs on the baseline.
Clear history on sleep and start again on wake. The graph fills for a minute after launch or wake.

The graphs fill the page. The page shows nothing about heat, because Bunlet has no verified CPU or GPU sensor mapping yet.

### Proposed temperature readings

Show Celsius only for verified sensor and chip combinations. Align temperatures on the right.
Show a dash for a missing sensor. Stop sensor reads when System leaves the screen.

## Decisions

- **Sample while the page is closed.** People open System after noticing a slowdown, so the useful minute has already passed.
  Clearing it on close removed that minute. Fifteen samples two seconds apart used 0.04% of one core on an M2 MacBook Air.
  Battery use was not measured. A tolerance of half a second lets macOS group the wakeups.
  Keeping old samples without new ones was rejected because it leaves a gap at the time in question.
  This replaces sampling only for visible pages (2026-12-26). (2027-01-01)
- **Hold history in `MacMetricsMonitor`.** All views share one buffer and one sampling loop.
  The buffer holds at most 31 readings. Nothing is written to disk. (2026-12-26)
- **Break lines after three seconds.** This allows one second of scheduling delay without drawing through a missed sample.
  The newest sample anchors the time axis. (2026-12-26)
- **Show no heat information until Bunlet can measure temperature.** The footer showed "Nominal" and "Temperatures unavailable".
  Neither helped explain a slow Mac. A warning shown only when macOS reports a hot Mac was rejected for the same reason.
  This replaces showing the Mac thermal state separately (2026-12-26). (2027-01-02)
- **Open:** Which CPU and GPU sensors can Bunlet identify reliably on supported Apple silicon Macs?
  See the [investigation](../../ARCHITECTURE.md#open-spikes). Missing sensors must not block the graphs. (2026-12-23)

## Out of scope

Long-term recording, background collection for graphs, elevated privileges and new helper processes.

## Done when

On a Mac, compare System with Statistics for a minute. The newest values agree for the same sample.
A missing GPU reading leaves CPU and RAM intact. Close the island for a minute and reopen System. The graph is full.
After wake, no line joins the old and new readings.

## Open work

### Implementation

- [ ] Check sensor access and record supported hardware or the reason to defer Celsius readings.
- [ ] Add verified readings where available. Test partial coverage.

### Verification

- [ ] Check sleep and wake with both Statistics and System open. Compare readings for one minute.
- [ ] Run the Mac checks and compare idle use with the [resource budgets](resource-efficiency.md).
