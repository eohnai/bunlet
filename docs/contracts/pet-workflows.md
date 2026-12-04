# Pet workflows

Limits, fallbacks and failure rules for pet reactions, movement and imported artwork, within decision
[0006](../specs/pets/custom-artwork.md#decisions) and [0020](../specs/pets/pet.md#decisions).

## Reactions

The app translates shared SessionStore snapshots into pet-owned moods. Pet imports no agent types.
Open requests take priority, then working, a failed turn, response ready, observed ended and ordinary
idle. Every mood has visible text/symbol even when optional art falls back to idle. Drag changes art only
when it does not hide attention. No silence implies end. A master or provider pause removes that
provider's sessions. Uninstalling Agents retains their observation state.

A completion cue means only an observed finished response. It requires a newly observed response-ready
identity (agent/session/turn/first Stop time) with SessionStore's accepted submit baseline. Existing ready records
at adapter startup/reinstallation do not cue. Deduplication is app-lifetime, at most 4096 identities.
Saturation suppresses further cues. Hidden/asleep/disabled pets consume without replay. Cues last two
seconds, use optional complete art (idle fallback) and at most one system Glass sound if enabled.
Reduce Motion retains text and a stable frame. No event or action is sent by the adapter.

## Movement and return

Pet works on the desktop without Notch or Agents. Pointer hits are limited to the rendered art's alpha
and the visible status badge. Transparent padding passes through. Left drag uses native screen coordinates
and never activates the app. The first drag movement hides installed Notch without destroying its view,
selection, drafts or retained notices. Dropping over the collapsed island return rectangle restores
Notch and places Pet beside/below it. Return Pet in the menu does the same. Without Notch it restores
a clamped desktop position. Show Notch explicitly restores the island while leaving Pet usable.

Save display identity and normalized x/y within the display's visible frame, plus detached state and size.
Use NSScreenNumber display identity, never absolute global coordinates. Missing displays fall back to main.
Invalid data falls back to lower right. Clamp size/origin after resize/display/wake/Space changes.
Use supported canJoinAllSpaces/fullScreenAuxiliary behavior. Sleep/hidden state cancels animation and
suppresses sounds. Waking restores state without replaying cues. Screen-reader tests remain excluded.

## Asset packs

Version 1 JSON manifest uses name (1–80 UTF-8 bytes) and animations keyed by the seven PetPose names.
Each animation has frames (simple ASCII basename without extension, PNG files in the same directory)
and frameDurationMs (40–10000). Idle is required. Optional missing poses fall back to idle.
Imported output contains no scripts, links, nested paths, atlases, archives or executable plugins.
The importer reads and copies only PNGs named in the manifest. Later work added sprite sheet conversion and transforms
for ordinary PNGs. [Custom artwork](../specs/pets/custom-artwork.md)

The manifest can be up to 64 KiB. A pack can contain up to 64 frames per pose and 128 unique PNGs. Each PNG can be
up to 2 MiB, with a total limit of 16 MiB for the encoded files and 32 MiB for decoded RGBA. Frames share the same
dimensions, with each axis between 1 and 1024 pixels. Require each file to contain a single PNG image with alpha
and to decode within those limits.
Import copies only validated bytes into a private staged Application Support directory, revalidates,
then atomically renames with exclusive-destination semantics to an app-generated UUID directory.
Listing scans at most 256 entries and offers at most 32 valid pack records. Temporary/unrecognized
entries are never selected. Cancellation or a save failure after rename may leave a valid unselected
copy. The active selection and prior assets remain intact. Bunlet never deletes packs automatically. It changes
the selection only after importing and saving the preference. An invalid or cancelled import keeps the current selection.
Saved selection stores only generated UUID, never a source path. Missing/invalid assets show built-in
fallback while preserving the saved preference and offering explicit recovery. Small selection, size,
sound and screen-relative placement preferences use UserDefaults. No pack or session data enters Git.

## Source provenance

Use original implementation, existing repository code and public documentation only. Do not import
company source, internal libraries, proprietary snippets or company-only dependencies (user instruction,
2026-11-06). This applies to the full MVP, including provider and terminal adapters.


Example custom pack (`manifest.json`, plus `idle-1.png` in the same folder):

```json
{"version":1,"name":"My pet","animations":{"idle":{"frames":["idle-1"],"frameDurationMs":150}}}
```

The loader rejects unsupported manifest keys/poses, non-ASCII frame basenames and mismatched frame
sizes. It validates PNG type, count, alpha and dimensions before bounded decoding. All frames in a
pack share dimensions. Imported frames are immutable in-memory bytes during playback, with a bounded
32 MiB/128-entry decoded image cache. Selecting a saved pack revalidates its assets. Failed selection
retains the active pet. A missing/invalid startup selection temporarily falls back to bundled artwork
and keeps its saved ID. Explicit Use Built-in Pet resets it even if pack storage is unavailable.


## Local-only imports

The user accepted offline PNG animation and sprite-sheet import and excluded the AI workflow.
Both inputs use the existing asset-only pack format and import transaction. The import needs no new dependency,
provider authentication, model call or generation prompt. The user paused the MVP goal while discussing the choice,
then resumed it during implementation. Navigation and handoff were still open at that point.

PNG source memory bounds account conservatively for 8/16-bit channels before ImageIO decode. Canonical
RGBA and generated outputs use 8-bit channels. Opaque/empty ordinary PNGs are rejected. No background
removal or new-pose synthesis is implied by local transforms.
