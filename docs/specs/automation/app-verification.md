---
summary: One command drives a separate copy of Bunlet through the island with fictional sessions and saves screenshots.
---

# App verification

Run this after an island change:

```bash
python3 scripts/verify-app.py
```

It builds Bunlet, starts a separate copy and opens the island. It lists two fictional sessions, visits all four pages
and answers one question. It checks the app's state after every step and prints the screenshot folder.
Your own Bunlet can keep running, and you can keep using the Mac. The copy ignores the mouse.

## Behavior

- `--app` uses an existing debug build. `--skip-capture` checks the state without screenshots.
  `--artifacts` chooses the screenshot folder, which must be outside the repository.
- The script builds in its own folder. Rebuilding the usual one would replace a running copy.
- A failed step names the expected and last state, and the script exits with an error.
- The script quits only the copy it started, and removes its temporary files and preferences.
- `scripts/check-standalone-pet.py` uses the same isolation to check the desktop pet.

## Isolation

`BUNLET_VERIFY_DIR` names a private folder directly inside a temporary directory. `NOTCH_PET_PREFERENCES_SUITE` names
the test preferences. Bunlet exits if either value is unsafe.

The copy keeps its socket, pets and token totals in that folder. It does not install hook launchers, set up agents,
read quotas, check for updates, register global shortcuts or respond to the mouse. The scripts compare the file details of your launchers
and agent hook files before and after the run. They never open those files.

## Commands and state

The script writes `command.json`. The app removes it, runs the command and writes `state.json`.

| Command | Does |
| --- | --- |
| `open`, `close` | Expands or collapses the island |
| `page` | Moves to `sessions`, `tokens`, `system` or `awake` |
| `question` | Opens the waiting question |
| `answer` | Selects one option by position and submits it |
| `capture` | Draws the island to `capture.png` |
| `quit` | Quits this copy |

The state holds the page, whether the island is open, the question phase, the session count and service start counts.
It holds no prompt, question or answer text.

## Limits

Commands skip the mouse, trackpad and keyboard. Check these on a Mac:

- swipes, hover and keyboard focus
- real agents and terminal return
- sleep and wake
- how the island looks above other windows, because screenshots show only its own view

## Open work

- [ ] Decide whether CI should run this check. A hosted Mac may have no usable display.

## Decisions

- **Ignore the mouse in the copy.** A click elsewhere or a pointer leaving the island closes it, so the check could
  fail while a person used the Mac. Closing on an outside press has its own unit test. (2027-01-01)
- **Drive the real app instead of a demo view.** Rendering tests cannot show that the socket, stores, window and pages
  work together. The cost is test-only code in the app. (2026-12-29)
- **Compile the commands into debug builds only.** A shipped app must not accept commands from a file. The scripts
  refuse a build without this mode, because it would start with the person's own setup. (2026-12-29)
- **Let the app draw its screenshots.** The macOS screenshot tool needs Screen Recording permission for each terminal.
  Drawing the view needs none, but leaves out other windows. (2026-12-29)
