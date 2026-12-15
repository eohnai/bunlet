---
summary: The White Holland Lop docks in the island, comes out onto the desktop when dragged, and reacts to agent sessions.
---

# The pet

## How it works

Bunlet ships the White Holland Lop as its default pet. Each pose has four frames at 150 ms per frame.
The pet lives in the island. Dragging the closed
pill down stretches the pill 1:1 with rubber-band resistance; crossing 50 points, or turning on **Show pet on desktop**
in Settings, brings the rabbit out onto the desktop and hides the island. Dragging the pet back over the island highlights
the notch return target with an alignment haptic, and dropping it (or turning the switch off) docks it again and shows
the island ([0020](#decisions)). Dropping near a display edge settles smoothly inside the visible frame unless Reduce
Motion is enabled. The switch follows changes made by dragging. The pet takes the pointer only where its artwork is
opaque. The pet session panel animates open and closed anchored to the pet with a warm translucent surface (solid under
Reduce Transparency).
The switch is disabled if the app has no artwork or no island to dock with.

`PetSessionAdapter` turns session snapshots into a mood: idle, working, attention, response ready, failed or ended.
Attention wins over working, working over failed, and failed over response ready. Failed shows a red badge.
The mood follows the sessions the island lists ([0032](../notch/session-island.md#decisions)), so
a hidden session does not change it. Ended sessions are never listed, so Ended shows when every session has ended.
The pet panel lists the same sessions as the island.
Working uses the running pose, attention uses its own, and every other mood uses idle. Dragging and the response-ready cue
have their own poses. The cue plays once per finished response. The [Settings gallery](../settings/settings.md#decisions) also previews play and sleep. A
text badge names every mood except idle, so the meaning survives artwork that has only an idle frame.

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
