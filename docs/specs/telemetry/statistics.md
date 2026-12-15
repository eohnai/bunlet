---
summary: Settings → Statistics shows daily Claude Code and Codex token totals from local session files, when the user turns counting on.
---

# Token statistics

## How it works

**Count tokens from local sessions**, at the top of **Settings → Statistics**, is off by default. While it is off, Bunlet
opens no session file. While it is on, Bunlet reads token counts from the files Claude Code and Codex keep on the Mac, and
uses them only to count tokens.

| Agent | Files | Fields read |
| --- | --- | --- |
| Claude Code | `projects/**/*.jsonl` under the Claude Code configuration folder | Record type, timestamp, request ID, message ID and model, and input, cache write, cache read and output counts |
| Codex | `sessions/**/*.jsonl` under the Codex configuration folder | Record type, timestamp, model from turn context, running totals and last-response counts from token records |

Bunlet skips lines without a usage or turn context marker and lines over 16 MB. It opens files read-only and keeps reads within the
two session folders. Claude Code writes counts alongside reply text, so the line passes through memory while Bunlet
extracts the counts.

- **When it reads.** macOS reports changed files, and Bunlet reads what was added to them about 3 seconds later. It does
  not poll. Reports for a folder come only when a file is closed, and Codex keeps its file open for a whole session, so
  Bunlet also follows the 64 most recent files in each folder one by one. At launch it catches up on files that changed
  while it was closed.
- **Claude Code.** Each response counts once by its ID, with its highest counts. Claude writes a response as several
  lines, and copies earlier responses into a new file when a session is resumed.
- **Codex.** A record counts its last response when the running total changed. A forked session starts from its parent's
  total, so the growth of the total is not used.
- **Days.** A response belongs to the local day in its own timestamp. The first opt-in includes earlier responses
  from today. After a pause, counting resumes from the moment you turn it back on, even after a reset or restart.

The page shows Claude Code and Codex for today, the last 7 days or the last 30 days. **New** is input, cache writes and
output. **Cached** is context the agent read again from its cache, usually most of the total. The daily chart follows the selected 7- or 30-day period. Hover to see the count for a day. A period with no counts shows a dash. If a file holds counts in an unknown form, the page says that totals are too
low.

While counting is on, **Island & Display → Activity bar → Today’s tokens** shows both agents' total including
cached tokens left of the notch. Clicking the count opens this page. The [activity bar](../notch/session-island.md#decisions)
can show speed and estimated cost. Developer checks and service status are below the charts.

**Activity** ranks models by total tokens. The first four appear by default. Earlier totals and responses without
a usable model name appear under **Unattributed**. **Output tok/s** divides newly reported output in the last 180
seconds by 180. This measures recent activity across sessions. It cannot measure a model’s streaming speed.
The visible rate updates every five seconds. Input-only activity shows zero output. A dash means no recent usage record is available.
An optional USD price per million tokens estimates the selected period’s cost across all models and cache reads.
With a price set, the daily chart also shows the peak estimated cost. Hover over a bar for the day’s cost.
Leave the price blank to hide estimates.

**Last 12 weeks** shows a column per week ending with today at the bottom right. Stronger color means more
tokens relative to the busiest day. Gray means no count is available. Hover over a day for its date, count and
optional cost. This history stays visible when you switch the period above it.

**This Mac → Show system activity** works even with counting off. Every two seconds while this page is visible,
Bunlet samples system-wide CPU busy time, the busiest GPU reporting utilization and memory used in GiB.
CPU needs two samples. Memory includes anonymous, wired and compressor pages less purgeable pages.
Missing driver readings show a dash. The expanded island can independently request the same readings. Sampling
stops when neither visible surface requests it, or when the Mac sleeps.

**What is saved.** Daily totals by agent and model for 90 days, the last Codex model per file, read positions, and one-way hashes of file paths and response
IDs, in `~/Library/Application Support/NotchPet/Statistics/`. New counts are saved at most once a minute. If Bunlet quits
before that, it reads the same lines again at the next launch. Turning the switch off keeps only daily totals and a
pause flag. Expired history is removed at launch and on local day changes even while counting is off.
**Reset Bunlet totals** clears the totals. Totals counted from the status line before 0040 are kept, without a split
into new and cached.

## Requirements

- No session file is opened while the switch is off.
- No message text, path, project or session name is saved, logged or sent.
- Session files never affect session state, rows, previews or replies.
- Tokens are never inferred from quota percentages, and quota is never estimated from tokens.
- Missing coverage stays missing, never zero.

## Out of scope

Cursor, actual charges, totals per project or session, and compressed Codex files (`.jsonl.zst`).

## Delivered

- [x] Count Claude Code and Codex tokens from local session files when counting is enabled.
- [x] Show per-agent totals in Statistics and today's combined count in the island.

## Open work

- [ ] Enable local counting and check the Statistics page shows each agent's totals.
- [ ] With today's tokens enabled in Display, finish a reply and watch the island count rise.
- [ ] Turn local counting off and confirm the island token count disappears.
- Codex compresses old session files. Whether it can compress one before Bunlet reads its end is not known.

## Decisions

- **Cancel pending transcript reads on pause.** Each read checks its counting interval before accepting a line.
  Otherwise a queued read can count a new reply before the resumed reader counts it again. (2026-12-15)

- **Reuse daily totals for history.** The heatmap and cost chart need no new reads or saved identifiers.
  The current price applies to every day, so the estimate changes with the price. A single rate makes the
  daily cost and token charts proportional. One chart covers both. (2026-12-15)
- **Keep a pause flag independently of totals.** Empty totals can mean either first use or a reset. Only first use
  backfills today. Record the switch time before queuing the read so immediate replies count. Older stores without
  a flag use today's totals to detect a resume. A calendar notification expires old history without polling or
  opening session files. Reject duplicate rows for the same agent and day as a damaged store, since the display
  requires one total per agent per day. (2026-12-15)

- **0049. Use Bunlet’s Swift counter for all activity.** A single opt-in reader keeps totals, model counts and speed
  consistent and works without a separate install or account. Only positive growth contributes. Use the most recent
  Codex turn context in the same file. Keep up to 32 validated model names per agent per day. Assign remaining
  usage to Unattributed so existing totals survive upgrades. (2026-12-15)
- **Keep rate and Mac readings in memory.** A three-minute window smooths bursts from completed responses. Reset
  and disabling counting clear it. Native Mach and IOKit gauges have separate consent because the readings describe
  the entire Mac. Cost requires a user-provided rate because local counts do not carry billed prices. (2026-12-15)

- **0040. Count only token usage from opted-in Claude Code and Codex session files.** Status-line counting missed
  desktop sessions and subagents. One default-off switch controls both agents, and the island total includes cached
  input. (2026-12-03)
- **0025. Start token statistics with Claude's status line.** The status line already reported counts, so a first
  version could keep 90 days of daily totals without reading transcripts (replaced 2026-12-03 by 0040). (2026-11-16)

See [resource efficiency decisions](../notch/resource-efficiency.md#decisions) for event-driven reads and [skill
history decisions](skill-history.md#decisions) for the separate collector direction.
