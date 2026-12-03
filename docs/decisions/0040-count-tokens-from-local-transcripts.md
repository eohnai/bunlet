# 0040: Count tokens from local transcripts, with a switch that is off by default

- Status: accepted
- Date: 2026-12-03
- Amends: [0019](0019-show-prompt-and-reply-previews.md) ("transcripts are never read") and
  [0025, item 6](0025-adopt-more-reference-behavior.md#decision) (token statistics from the status line)
- Replaces: the status-line counting proposed in pull request #57, closed without merging. Number 0039 was used only there.

## Context

Bunlet counts tokens from Claude Code's status line. That source misses most of the user's work:

- It appears to run only in Claude's terminal app. On the user's Mac, about 98% of the saved Claude usage lines came
  from the desktop app.
- It leaves out subagents, and it can skip responses that arrive in quick succession.
- Another app can replace the status-line entry, which stops counting. The reference island did this on 2026-12-03.
- Codex reports no token counts through its hooks or App Server.

Claude Code and Codex already save each session as a file on the Mac, with token counts beside every response. The
reference island counts from these files. The user asked whether Bunlet can do the same.

The same files hold prompts, replies, code and command output. Bunlet has promised not to read them, so reading any
part of them is a change of rule, not only a change of source.

## Options

- **Keep the status line (pull request #57):** no transcript is opened. Counts cover terminal Claude sessions only, and
  only while Bunlet's status-line entry is connected.
- **Read only token counts from local transcripts:** covers Claude's terminal and desktop sessions, subagents and
  Codex, and needs no setup in either agent. Bunlet opens private files, in formats that neither agent documents as
  stable.
- **Read transcripts for more, such as titles and activity:** richer rows, but Bunlet would then use conversation
  content.

## Decision

Read only token counts from local transcripts. The user accepted this on 2026-12-03, with one switch for both agents
and cached tokens included in the island's count.

Add one switch, **Count tokens from local sessions**, at the top of **Settings → Statistics**. It is off by default.
Transcripts become the only source of token counts. The status line keeps supplying quota.

**The rule.** With the switch off, Bunlet never opens a transcript. With it on, Bunlet may open the session files below
only to count tokens. It never uses them for session state, rows, previews, replies or diagnostics.

**What is read.**

| Agent | Files | Fields |
|---|---|---|
| Claude Code | `projects/**/*.jsonl` in its configuration folder | `type`, `timestamp`, `requestId`, `message.id`, `message.model`, and the input, cache write, cache read and output counts in `message.usage` |
| Codex | `sessions/**/*.jsonl` in its configuration folder | `type`, `timestamp`, and the total and last-response counts in `token_count` records |

- A line without a usage marker is skipped without being decoded. A matching Claude line also contains the reply, so it
  passes through memory while the counts are found. Only the fields above are decoded.
- Nothing from a transcript is sent anywhere. Message text, file paths, project names and session names are never saved
  or logged.
- Bunlet opens files read-only, follows no symbolic links out of the two folders, and skips lines over 16 MB.

**What is saved.** Per day and agent: fresh input, cache writes, cache reads and output, for 90 days. To avoid counting
twice, Bunlet also saves how far it has read in each file and one-way hashes of response IDs, within fixed limits.
These live in Bunlet's Application Support folder.

**How each response is counted.**

- **Claude:** once per response ID, across all files. Claude writes one response as several lines, and copies earlier
  responses into a new file when a session is resumed or forked. For repeated lines the highest counts are used.
- **Codex:** a record counts its last response when the running total has changed since the previous record. Counting
  the growth of the total instead would count inherited history again in a forked session.
- Codex includes cached input in its input count, so cached tokens are separated and never added twice.
- A response belongs to the local day in its own timestamp, not the day Bunlet read it.

**When it reads.** macOS reports changes in the two folders, and Bunlet reads only the new part of a changed file after
a short delay. It does not poll. At launch it catches up on files changed while it was closed. This follows the
idle-energy rule in [D1](../DECISIONS.md#d1-make-low-idle-energy-use-a-release-requirement).

**Turning it on and off.** Counting starts with responses from the day the switch is turned on. Earlier days are not
filled in, because Codex compresses older files and Claude deletes them, so past totals would look complete and not be.
Totals already collected from the status line are kept. Turning the switch off stops all reading and deletes the saved
positions and hashes. The daily totals stay until **Reset**.

**What the user sees.** Statistics shows Claude Code and Codex separately and splits cached from new tokens, because
cache reads are most of the total. The island's token count adds both agents, includes cached tokens as the reference
does, and is hidden while the switch is off. If a file format changes and counts can no longer be read, Statistics says
so instead of showing zero.

## Not included

Cursor, costs in money, per-project or per-session totals, compressed Codex files, remote machines, and any upload or
sharing. Session rows keep using hooks only.

## Consequences

- The README and specs can no longer say that Bunlet never reads transcripts. When this is built, they say that it
  reads token counts from them only when the user turns this on.
- The file formats are not a public interface. A Claude or Codex update can stop counting until Bunlet is updated.
- Totals will not match another tool exactly. Tools differ on forks, subagents, cached tokens and compressed files.
- Pull request #57 is closed without merging. It also found that Claude's request counter restarts when a session is
  resumed.

## Evidence

Checked on the user's Mac on 2026-12-03 by reading token counts, times, IDs and the app that wrote each line, with no
message text:

- Claude: 172 files, 31 MB, read in 0.5 seconds. 7,106 usage lines held 2,876 distinct responses, and 263 of those
  appeared in more than one file.
- Codex: 18 uncompressed files, read in 0.7 seconds. In all 2,421 later records, the total grew by exactly the last
  response. Two sessions began with inherited totals.
- Codex had compressed about 16,700 older files. None of them had changed in the last 15 days.

Not yet checked: the energy cost, a live session, and whether a Codex file can be compressed before Bunlet reads its
end.
