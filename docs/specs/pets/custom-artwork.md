---
summary: Import pet artwork or copy a prompt and bring the generated PNG back to Bunlet.
---

# Custom pet artwork

## How it works

Settings → Pet → Custom Pet shows a preview of the current artwork. **Change** lists the available pets
when there are imports. **Import** offers three formats. Each produces the same pack format
([0006](#decisions)): a `manifest.json` with named PNG frames. Packs hold data
only, never executable code.

- **Pet pack** loads a folder with `manifest.json` and its frames.
- **PNG image** turns one transparent PNG into six 256-pixel frames for each of the seven poses, 150 ms per frame,
  using only translation, rotation and scaling of the original pixels. The PNG must have alpha, visible content and some
  transparency. It can be at most 2 MiB encoded, 1 to 1,024 pixels per side, and 4 MiB decoded.
- **Sprite sheet** slices a PNG with exactly seven equal-height rows (idle, play, sleep, running, attention,
  complete, drag) of square cells. Transparent trailing padding is allowed, but gaps before visible cells are rejected.
  An empty optional row falls back to idle, and an empty idle row is invalid. Cells are 1 to 1,024 pixels, with up to 64
  columns, the sheet is at most 8,192 pixels per side, 16 MiB encoded and 32 MiB decoded, and the result keeps at most
  128 frames.

All three go through `PetLibraryModel` and `PetPackLibrary`: guarded reads, private staging in Application Support,
validation, an exclusive rename, then a saved selection. One import runs at a time and can be cancelled.

### Create artwork with your own tools

Open **Create with AI**. Describe the pet, choose a style and indicate whether you will attach a reference.
Click **Copy Prompt**. Paste the text into your image generator and attach the reference there.
Download the result, then click **Import PNG** in the same window. You can reopen it and import without
entering the description again.

The generated sheet must be a transparent 1024 × 1792 PNG with four 256-pixel frames per pose.
Bunlet checks all 28 cells for visible artwork and at least one fully transparent pixel of padding on each side.
A blank frame or missing margin produces a row and column number. Bunlet cannot verify what the poses depict.
The ordinary **Sprite sheet** importer still accepts other grid sizes and optional poses.

## Requirements

- An invalid, cancelled or failed import never changes the selected pet. The built-in rabbit is always recoverable.
- Each frame is at most 2 MiB. A pack is at most 16 MiB encoded and 32 MiB decoded.
- Imported files stay in Application Support, outside the repository.
- Bunlet makes no generation requests and stores no provider credentials. The user chooses what to send
  to an external tool. That tool's privacy rules and usage limits apply.

## Delivered

- [x] Import a pet pack, transparent PNG or seven-row sprite sheet through the same validated pet library.
- [x] Copy a prompt and import the generated sheet directly in the same window.

## Open work

- [ ] Import real artwork in each of the three formats and check frame bounds, transparent edges and timing.
- [ ] Reject invalid, opaque, empty and oversized inputs while preserving the selected pet.
- [ ] Cancel an import and confirm the previous selection survives relaunch.

## Decisions

- **0050. Keep image generation in the user's tool.** A local prompt works with a separate image generator.
  Native validation lets users import the PNG directly without installing a skill or running scripts.
  Separate checks preserve existing sprite sheets with fewer frames. (2026-12-15)

- **0006. Use a versioned JSON manifest and transparent PNG frames.** Frame sequences are easier to author than an
  atlas with frame coordinates. One idle frame can serve as the fallback for missing animations. (2026-10-22)

The [pet workflow contract](../../contracts/pet-workflows.md) defines the limits and fallbacks.
