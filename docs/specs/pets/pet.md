---
summary: The White Holland Lop docks in the island, comes out onto the desktop when dragged, and reacts to agent sessions.
---

# The pet

## How it works

Bunlet ships the White Holland Lop as its default pet. Each of its seven poses has four frames at 150 ms per frame. The pet lives in the island. Dragging the closed
pill down stretches the pill 1:1 with rubber-band resistance; crossing 50 points, or turning on **Show pet on desktop**
in Settings, brings the rabbit out onto the desktop and hides the island. Dragging the pet back over the island highlights
the notch return target with an alignment haptic, and dropping it (or turning the switch off) docks it again and shows
the island ([0020](#decisions)). Dropping near a display edge settles smoothly inside the visible frame unless Reduce
Motion is enabled. The switch follows changes made by dragging. The pet takes the pointer only where its artwork is
opaque. The pet session panel animates open and closed anchored to the pet with a warm translucent surface (solid under
Reduce Transparency).
The switch is disabled if the app has no artwork or no island to dock with. **Show or dock the pet** in
Settings → Shortcuts uses the same actions. It has no key until the user assigns one.

`PetSessionAdapter` turns session snapshots into a mood. A working session can show Reading or Editing.
Attention wins over working, working over failed, and failed over response ready. Failed shows a red badge.
The mood follows the sessions the island lists ([0032](../notch/session-island.md#decisions)), so
a hidden session does not change it. Ended sessions are never listed, so Ended shows when every session has ended.
Click the pet’s speech bubble to open its floating monitor. Drag **Sessions** to move it independently across
displays. The return arrow attaches it to the pet again. Closing or docking the pet ends the detached placement.
The compact control switches between full cards and status rows. Both share pins with the island. Jumping to a
session closes the attached panel and leaves a detached monitor open.
Among working sessions the most recent one supplies the tool name. File edits use the play pose, reading and search
use idle, and other work uses running. An open request and a failed turn use attention. Dragging and the response-ready
cue have their own poses. The cue plays once per newly finished, listed response, including a response without a turn
ID. A text badge names every mood except idle. The [Settings gallery](../settings/settings.md#decisions) shows all seven poses.

**Idle reactions** controls what happens while the visible pet is idle, ended or waiting after a completed response.
Standard switches to the sleep pose after five minutes. Playful switches after two minutes and plays a two-second
greeting when the pet appears idle. Quiet keeps the idle pose. Work, a request, dragging or hiding the pet interrupts
the rest timer. A sleeping pose never ends the session or dismisses a badge.

Settings → Pet sets the pet's size from 50% to 150%. Bunlet saves the size, the selected artwork and one
desktop position. The position is a display and a relative point on it. It is clamped back on screen after display
changes, wake and Space changes.

## Requirements

- A single idle frame is enough. A missing optional pose falls back to a visible one.
- Hidden or sleeping surfaces stop animation. Reduce Motion shows a stable pose.
- Showing the pet never takes keyboard focus.
- "Complete" means response ready, never that the task succeeded.
- The `Pet` module imports no session or event types. The app owns the adapter.

## Out of scope

- Custom artwork: [custom-artwork](custom-artwork.md).

## Delivered

- [x] Dock and undock the rabbit and select its pose from the listed sessions.

## Open work

- [ ] Drag the rabbit out and back, then repeat with the **Show pet on desktop** switch.
- [ ] Check pet placement across display changes, Spaces, sleep and wake.
- [ ] Exercise each mood and confirm the response-ready cue plays once per finished response.
- [ ] Check Reduce Motion and hidden or asleep playback.
- [ ] Measure CPU and memory with the rabbit animated ([resource efficiency](../notch/resource-efficiency.md)).

## Decisions

- **Reuse the pet panel as the monitor.** Its existing floating window already follows Spaces and shows the
  island's sessions. A drag releases the anchor. Height changes then preserve the top edge on its chosen screen.

- **Use the current tool and the existing poses for reactions.** The hook reports a tool name. It cannot tell whether a
  shell command runs a test. The pet keeps the general working pose for shell commands. A view-owned delay makes the
  sleep pose interruptible without any polling. (2026-12-15)

- **Use the White Holland Lop for the built-in pet.** Its distinct animations let users see session reactions
  without importing artwork. This updates the artwork in 0020. Keeping the built-in selection ID preserves
  saved choices. The island and menu bar keep the lionhead mark. (2026-12-15)

- **0013. Ship one native app with an independent pet module and optional agent setup.** The pet must work for people
  without coding agents. A separate download would add another release path (replaced 2026-11-12 by 0020). (2026-10-30)
- **0020. Ship one app with pet mode and a built-in white lionhead rabbit.** The user wanted the reference's
  dock-and-detach behavior in one install. Replace feature installation, keeping optional per-agent connections.
  (2026-11-12)

See the [artwork decisions](custom-artwork.md#decisions) and the [pet workflow
contract](../../contracts/pet-workflows.md).
