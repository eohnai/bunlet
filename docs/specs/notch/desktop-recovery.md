---
summary: The island keeps its state across displays, Spaces, fullscreen and sleep, and follows native focus and keyboard rules.
---

# Desktop behavior and focus

## How it works

**Displays and sleep.** The app keeps one hosting view for the island across hiding, display changes, sleep and Spaces,
so selection, field focus and drafts survive. The header height, cutout width and frame update for the current display
without replacing the view. With **Display preference** set to Main display, the island stays on the display with the
menu bar. Automatic follows the display that holds the active app's front window, and uses the main display when it finds
none. The panel joins all Spaces and shows beside fullscreen apps unless **Hide in
fullscreen** is on. Then the closed island hides until the pointer rests on its spot
([session island](session-island.md#how-it-works)). Sleep hides the panel and wake restores it. While the pet is out, the island stays hidden until the
pet returns.

**Focus and keyboard.** The island, pet and Settings use native SwiftUI controls, so Tab, Space and Return work as
usual. Only **Open Sessions** and **Respond** take focus. Incoming events never activate the app. Escape collapses the
island and returns focus to the previous app, but only while Bunlet owns focus. A click outside the island closes it
and leaves focus where the click put it. The island has no separate button to end editing.

**Pointer and motion.** The island's transparent corners pass clicks through, following its rounded shape, and a mouse
drag stays owned until mouse-up. The pet takes the pointer only where its artwork is opaque. Reduce Motion turns off
panel geometry transitions and frame animation. Hidden or sleeping surfaces cancel prompt and quota timers, while
monitoring keeps running.

## Requirements

- Automatic recovery never activates the app or takes focus.
- VoiceOver testing is excluded from acceptance at the user's request. Native labels stay in place.

## Delivered

- [x] Keep the island's hosting view across display and Space changes so its selection and draft survive.

## Open work

- [ ] Add and remove a display and check that the island adapts to its size and cutout.
- [ ] Check island visibility and placement across fullscreen, Space changes, sleep and wake.
- [ ] Use Tab, Space, Return and Escape and confirm focus returns correctly while drafts and selection survive.
- [ ] Click through the transparent corners and check the underlying window receives the click.
- [ ] Enable Reduce Motion and verify transitions stop.
- [ ] Check that hidden or sleeping surfaces stop their timers.

## Decisions

- **0001. Use SwiftUI and AppKit.** The user preferred the native stack over Electron. AppKit gives Bunlet direct
  control over window placement, focus and dragging. ^[inferred] (2026-10-22)
- **D4. Target macOS 14 and use `@Observable` for stores and controllers.** The user chose the platform that supports
  the Swift practices guide and current observation APIs over retaining macOS 13. (2026-10-31)
- **D8. Exclude VoiceOver and screen-reader testing from feature acceptance.** The user chose to remove it instead of
  deferring a required check. Keep native labels, keyboard controls, Reduce Motion and focus behavior. (2026-11-02)
