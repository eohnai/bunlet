---
summary: Bunlet tracks Codex in the ChatGPT app and Claude Code in the Claude app, and clicks return to that app.
---

# Desktop coding sessions

## How it works

Bunlet finds the coding runtimes bundled with the ChatGPT and Claude desktop apps, even with no standalone CLI, and
sets up the same owned hooks as for the CLIs. If Claude's runtime is not downloaded yet, opening Claude's Code tab once
downloads it, and Bunlet picks it up while running ([0029](monitoring-controls.md#decisions)).
Codex still asks the user to review the new hooks. After that, a fresh thread, or an existing one after a config
reload, sends events.

Clicking a desktop session opens the observed Codex thread through the `codex` URL scheme, falling back to activating
the ChatGPT app when macOS rejects the URL. A Claude desktop session brings the Claude app forward.

## Requirements

- Setup preserves other settings and the normal hook review, as for the CLIs.
- Bunlet runs from /Applications on Apple silicon, macOS 14 or later. Release builds have an ad-hoc code signature and
  are not notarized.

## Delivered

- [x] Track Codex sessions in ChatGPT and Claude Code sessions in Claude Desktop.

## Open work

- [ ] Trigger a permission request in each desktop app and check its notification.
- [ ] Finish a turn in each desktop app and check its completion alert.
- [ ] Select each session and confirm return to the Codex thread when available or to the Claude app.

## Decisions

- **0027. Use the local coding runtimes bundled with ChatGPT and Claude Desktop.** The user wanted desktop sessions to
  work without installing separate CLIs. Reuse the local hooks and return to the observed thread or host. (2026-11-24)

See [monitoring decisions](monitoring-controls.md#decisions) for setup triggers and the retry when a runtime is
missing.
