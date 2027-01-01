# Tokens page

Check which agent and model used the most tokens without leaving the island.

Needs: island-pages

## Behavior

On the second page, put Today, 7 days and 30 days above the selected period's total.
Default to Today. Keep the selection while the island stays open.
Use the same local days and [counting rules](../telemetry/statistics.md#behavior) as Statistics.

- Show the total including cached reads. Show estimated USD cost only when the user supplied a price.
- Put the model list directly below the total, then the agents, then the daily chart.
- List Claude Code and Codex in aligned rows with New, Cached and Total columns.
  Keep older unsplit counts in Total. Explain why the columns can differ.
- For 7 and 30 days, draw one bar per day on a common scale starting at zero.
  Show the date and exact count on hover, click or keyboard focus. Leave missing days blank.
  Today has no hourly chart because Bunlet saves daily totals.
- Rank models by period total. Show the first four and offer "Show all" when more exist.
  Preserve Unattributed. Let long names truncate before counts and expose the full name on focus or hover.
- Label recent output "Last 3 min" with units of tok/s. Keep it separate from the period totals.
  Refresh it every five seconds while visible. Keep the period control visible as details scroll.

When counting is off, show "Token counting is off" and "Open Statistics".
Do not enable counting or open files on navigation. Hide totals immediately when counting stops.
Show a dash for missing data. Keep measured zero visible. Carry over incomplete coverage warnings.
Keep exact counts available when space requires shorter numbers.

## Decisions

- **Put models first.** At the default height, the 7-day view ended after the agents and hid the models.
  The cost is that the daily chart needs scrolling. (2027-01-01)
- **Share the Statistics counter.** Read `TokenStatistics` directly. A second reader could disagree with Statistics and would duplicate access to session files.
  Keep [consent and retention](../telemetry/statistics.md#decisions) unchanged. (2026-12-24)

## Out of scope

New providers, project or session totals, quota predictions, billing records and changes to the Settings charts.

## Done when

On a Mac with fictional usage, compare all three periods with Statistics.
Change the price and check the estimate. Turn counting off and reopen Tokens.
The page shows the off state and starts no transcript reads.

## Open work

### Verification

- [ ] Check keyboard lookup across a local day change and focus on long model names.
- [ ] Check the visible rate and estimate after pausing, resetting and removing the price.
- [ ] Run the Mac comparison at the minimum island width and default height.
