---
summary: Users replace the rabbit with a pet pack, an animated PNG or a sprite sheet, all converted offline into one pack format.
---

# Custom pet artwork

## How it works

Settings → Pets and Icons → Custom Pet shows a preview of the current artwork. **Change** lists the available pets
when there are imports. **Import** offers three formats. Each produces the same pack format
([0006](#decisions)): a `manifest.json` with named PNG frames. Packs hold data
only, never executable code.

- **Import Pet Pack** loads a folder with `manifest.json` and its frames.
- **Animate PNG** turns one transparent PNG into six 256-pixel frames for each of the seven poses, 150 ms per frame,
  using only translation, rotation and scaling of the original pixels. The PNG must have alpha, visible content and some
  transparency. It can be at most 2 MiB encoded, 1 to 1,024 pixels per side, and 4 MiB decoded.
- **Import Sprite Sheet** slices a PNG with exactly seven equal-height rows (idle, play, sleep, running, attention,
  complete, drag) of square cells. Transparent trailing padding is allowed, but gaps before visible cells are rejected.
  An empty optional row falls back to idle, and an empty idle row is invalid. Cells are 1 to 1,024 pixels, with up to 64
  columns, the sheet is at most 8,192 pixels per side, 16 MiB encoded and 32 MiB decoded, and the result keeps at most
  128 frames.

All three go through `PetLibraryModel` and `PetPackLibrary`: guarded reads, private staging in Application Support,
validation, an exclusive rename, then a saved selection. One import runs at a time and can be cancelled.

## Requirements

- An invalid, cancelled or failed import never changes the selected pet. The built-in rabbit is always recoverable.
- Each frame is at most 2 MiB. A pack is at most 16 MiB encoded and 32 MiB decoded.
- Imported files stay in Application Support, outside the repository.
- No AI generation, prompts, accounts or network requests.

## Delivered

- [x] Import a pet pack, transparent PNG or seven-row sprite sheet through the same validated pet library.

## Open work

- [ ] Import real artwork in each of the three formats and check frame bounds, transparent edges and timing.
- [ ] Reject invalid, opaque, empty and oversized inputs while preserving the selected pet.
- [ ] Cancel an import and confirm the previous selection survives relaunch.

## Decisions

- **0006. Use a versioned JSON manifest and transparent PNG frames.** Frame sequences are easier to author than an
  atlas with frame coordinates. One idle frame can serve as the fallback for missing animations. (2026-10-22)

The [pet workflow contract](../../contracts/pet-workflows.md) defines the limits and fallbacks.
