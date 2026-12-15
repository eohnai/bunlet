---
summary: Clicking a session jumps to the pane or app it runs in. Navigation is optional and never needed for monitoring.
---

# Return to a terminal or desktop session

## Behavior

The helper reports where the agent runs: a tmux, Otty, iTerm2, WezTerm or kitty pane, or an Apple Terminal tab, when it can
identify one, an editor, or otherwise the nearest parent app bundle, found by walking up to 12 parent processes
([0025](../actions/local-responses.md#decisions),
[0026](#decisions)). Clicking a session jumps in this order:

1. The exact pane or window the hook reported.
2. An iTerm2 pane the user linked to that session by hand.
3. The app the agent reported running in.
4. The terminal app chosen in Settings.

For tmux, Bunlet selects the pane, then activates the app of the most recently active client showing that session.
iTerm2 panes are selected by session unique ID through AppleScript, WezTerm through `wezterm cli activate-pane`, kitty
through `kitten @ focus-window` (which needs kitty's remote control), and Otty through `otty-cli pane focus`. Apple
Terminal tabs are selected through AppleScript too. Both need macOS Automation approval. Typed follow-ups work only for Otty and tmux panes at a finished turn.

## Requirements

- Monitoring, alerts, quota and pet reactions work without any terminal metadata or terminal app.
- Bunlet never launches a terminal app or creates a pane as a fallback, and never reads terminal content or history. For a
  session in an editor, it opens the project folder in that editor, which starts the editor if it is closed.
- A user link is kept in memory under the exact session key and dropped when the session ends.
- A stale, conflicting or missing target fails closed. A timeout is reported as uncertain and is not retried.
- At most 128 links and one navigation at a time. Each command it runs has a 3-second deadline.

## Open work

- [ ] Check exact pane focus, duplicate and reused IDs, denied Automation and timeouts in iTerm2, WezTerm and kitty.
- [ ] Check app-only and manual return in other terminals with Claude and Codex.
- [ ] Exercise pane focus, send-text from a file and Enter through the real Otty CLI.

iTerm2, WezTerm and kitty are unavailable on the development Mac.

## Decisions

- **0012. Make monitoring and pet reactions independent of Otty.** The user wanted Otty to be optional. An exact pane,
  opening the host app and having no target are distinct results because exact-pane support varies by terminal.
  (2026-10-30)
- **0026. Discover the host app from a bounded parent walk and use exact adapters where available.** A fixed list
  missed terminals. Keep app activation and the manual iTerm2 link as fallbacks, and keep typing limited to Otty and
  tmux. (2026-11-16)
- **0025. Use the terminal identity carried by each hook.** Selecting the observed pane, tab or editor project gives a
  better target than always opening the chosen app. Manual iTerm2 linking and app activation remain fallbacks.
  (2026-11-16)

## Desktop coding sessions

Bunlet finds the coding runtimes bundled with the ChatGPT and Claude desktop apps, even with no standalone CLI, and
sets up the same owned hooks as for the CLIs. If Claude's runtime is not downloaded yet, opening Claude's Code tab once
downloads it, and Bunlet picks it up while running ([0029](integration-health.md#monitoring-controls-decisions)).
Codex still asks the user to review the new hooks. After that, a fresh thread, or an existing one after a config
reload, sends events.

Clicking a desktop session opens the observed Codex thread through the `codex` URL scheme, falling back to activating
the ChatGPT app when macOS rejects the URL. A Claude desktop session brings the Claude app forward.

## Desktop coding sessions requirements

- Setup preserves other settings and the normal hook review, as for the CLIs.
- Bunlet runs from /Applications on Apple silicon, macOS 14 or later. Release builds have an ad-hoc code signature and
  are not notarized.

## Desktop coding sessions open work

- [ ] Trigger a permission request in each desktop app and check its notification.
- [ ] Finish a turn in each desktop app and check its completion alert.
- [ ] Select each session and confirm return to the Codex thread when available or to the Claude app.

## Desktop coding sessions decisions

- **0027. Use the local coding runtimes bundled with ChatGPT and Claude Desktop.** The user wanted desktop sessions to
  work without installing separate CLIs. Reuse the local hooks and return to the observed thread or host. (2026-11-24)

See [monitoring decisions](integration-health.md#monitoring-controls-decisions) for setup triggers and the retry when a runtime is
missing.
