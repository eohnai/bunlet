---
summary: A white lionhead rabbit docks in the island, comes out onto the desktop when dragged, and reacts to agent sessions.
---

# The pet

## How it works

Bunlet ships an original white lionhead rabbit as its default pet. The pet lives in the island. Dragging the closed
pill down more than 50 points, or choosing **Show Pet**, brings it out onto the desktop and hides the island. Dragging
the pet back over the island, or choosing **Return Pet**, docks it again and shows the island
([0020](../../decisions/0020-one-app-with-pet-mode.md)). The pet takes the pointer only where its artwork is opaque.
The **Show pet on desktop** switch in Settings performs the same actions and follows docking changes made by dragging.
The switch is disabled if the app has no artwork or no island to dock with.

`PetSessionAdapter` turns session snapshots into a mood: idle, working, attention, response ready, failed or ended.
Attention wins over working, working over failed, and failed over response ready. Failed shows a red badge.
The mood follows the sessions the island lists ([0032](../../decisions/0032-list-sessions-like-the-reference.md)), so
a hidden session does not change it. Ended sessions are never listed, so Ended shows when every session has ended.
The pet panel lists the same sessions as the island.
Each mood picks a pose from the artwork's seven rows: idle, play, sleep, running, attention, complete and drag. A
response-ready cue plays once per finished response. A text badge spells out attention, failed and ended, so the
meaning survives artwork that has only an idle frame.

Settings → Pets and Icons sets the pet's size from 50% to 150%. Bunlet saves the size, the selected artwork, the sound choice and the
desktop position. The position is stored per display as a normalized origin, and is clamped back on screen after
display changes, wake and Space changes.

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

- [ ] Drag the rabbit out and back, then repeat with Show Pet and Return Pet.
- [ ] Check pet placement across display changes, Spaces, sleep and wake.
- [ ] Exercise each mood and confirm the response-ready cue plays once per finished response.
- [ ] Check Reduce Motion and hidden or asleep playback.
- [ ] Measure CPU and memory with the rabbit animated ([resource efficiency](../notch/resource-efficiency.md)).

## Decisions

[0006](../../decisions/0006-import-asset-only-pet-packs.md) asset-only packs,
[0020](../../decisions/0020-one-app-with-pet-mode.md) one app with a pet mode,
[pet workflow contract](../../contracts/pet-workflows.md) limits and fallbacks.
