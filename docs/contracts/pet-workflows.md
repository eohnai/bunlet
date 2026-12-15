# Pet workflows

Limits, fallbacks and failure rules for pet reactions, movement and imported artwork, within decisions
[0006](../specs/pets/custom-artwork.md#decisions) and [0020](../specs/pets/pet.md#decisions).

## Reactions

The app turns session snapshots into pet moods. The `Pet` module imports no agent types. An open request comes first, then
working, a failed turn, response ready, ended and idle. Every mood except idle has a text label, so the meaning survives
artwork that has only an idle frame. The attention pose stays while the pet is dragged. A quiet session is not treated as
ended. Pausing an agent removes its sessions. [Pet reactions](../specs/pets/pet.md#decisions) maps the most recent
working session's tool to the reading, editing or general working mood and defines the optional idle timer.

A completion cue plays for two seconds when a session newly reports a finished response to a prompt that Bunlet saw. It uses
the complete pose, or idle without one. Sessions that were already finished when the pet started do not cue. Each response
cues once per app run. Bunlet remembers up to 4,096 of them and then stops cueing. A hidden or sleeping pet skips the cue
and does not replay it. The cue is silent, because sounds have their own settings. Reduce Motion keeps the label and a
still frame.

## Movement and return

The pointer affects only the opaque pixels of the artwork and the status badge. Clicks on transparent padding pass
through. Dragging never activates the app.

The first drag movement hides the island and keeps its view, selection, drafts and notices. Dropping the pet over the closed
island docks it: the pet window hides and the island returns. The **Show pet on desktop** switch in Settings does the same.
**Show Notch** brings the island back and leaves the pet out. If no display can show the island, the pet stays on the desktop.

Bunlet saves the display's identifier, a relative position within its visible area, whether the pet is out, and its size. A
missing display falls back to the main one. Invalid data falls back to the lower right corner. The position is clamped to the
screen after a resize, display change, wake or Space change. Hiding or sleeping stops animation, and waking does not replay
cues.

## Asset packs

A pack is a folder with `manifest.json` and the PNG frames it names. For example, with `idle-1.png` in the same folder:

```json
{"version":1,"name":"My pet","animations":{"idle":{"frames":["idle-1"],"frameDurationMs":150}}}
```

| Part | Rule |
| --- | --- |
| Manifest | Version 1, at most 64 KiB, with only the keys shown above |
| Name | 1 to 80 UTF-8 bytes, without control characters |
| Poses | `idle`, `play`, `sleep`, `running`, `attention`, `complete` and `drag`. Only `idle` is required |
| Frames per pose | 1 to 64, each a plain ASCII file name without its extension |
| Frame duration | 40 to 10,000 ms |
| Frames per pack | At most 128 different PNGs, all the same size |
| One PNG | At most 2 MiB and 1 to 1,024 pixels per side, one image with alpha |
| Whole pack | At most 16 MiB encoded and 32 MiB decoded |

Missing poses fall back to idle. A pack holds no scripts, links, nested folders or archives.

Bunlet copies only the PNGs that the manifest names into a private staging folder in Application Support. It checks them
again, then renames the folder to a new random ID. It scans at most 256 entries and offers at most 32 packs. Cancelling, or a
failed save after the rename, can leave a valid pack that is not selected. Bunlet never deletes packs by itself.

The selection changes only after the import and the preference are both saved, so a failed or cancelled import keeps the
current pet. Bunlet saves the pack's ID, never the original path, and checks the pack again when it is selected. A missing or
invalid pack at launch shows the built-in rabbit and keeps the saved choice. **Use Built-in Pet** resets it. The decoded
image cache holds at most 128 images and 32 MiB.

## Images and sprite sheets

Both are converted on the Mac into the same pack format, without a network request or a new dependency. The
[custom artwork spec](../specs/pets/custom-artwork.md) lists their limits. Opaque and empty images are rejected. Bunlet
moves, rotates and scales the original pixels. It does not remove backgrounds or draw new poses.

## Source provenance

Use original work, existing repository code and public documentation only. Do not import company source, internal
libraries, proprietary snippets or company-only dependencies. The user set this rule on 2026-11-06 for the whole app,
including agent and terminal adapters.
