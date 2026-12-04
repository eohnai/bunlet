---
summary: Clicking a session jumps to the pane or app it runs in. Navigation is optional and never needed for monitoring.
---

# Jump to a session's terminal

## How it works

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

## Delivered

- [x] Resolve a reported session target to a pane or app and expose a fallback when the target is missing.

## Open work

- [ ] Check exact pane focus, duplicate and reused IDs, denied Automation and timeouts in iTerm2, WezTerm and kitty.
- [ ] Check app-only and manual return in other terminals with Claude and Codex.
- [ ] Exercise pane focus, send-text from a file and Enter through the real Otty CLI.
- [ ] Extend the Python event contract and bridge checks in `scripts/check-event-contract.py` and `scripts/check-event-bridge.py` to cover terminal metadata beyond Otty.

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
