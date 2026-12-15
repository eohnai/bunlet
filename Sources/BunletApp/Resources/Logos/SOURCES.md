# Provider logos

The user supplied these files from [LobeHub](https://lobehub.com/) on 2026-11-02.
Bunlet renames the files and sets the SVG width and height to 24 to match their view boxes.
CoreSVG rasterizes the original `1em` dimensions as single pixels in SwiftUI. The Codex path also separates adjacent arc flags with spaces for CoreSVG. Geometry and colors are unchanged.
LobeHub is a third-party icon collection, not either provider's official brand site.

| Bundled file | Original filename | Upstream source |
|---|---|---|
| `codex.svg` | `codex-color.svg` | [Lobe Icons source](https://github.com/lobehub/lobe-icons/blob/master/packages/static-svg/icons/codex-color.svg) |
| `claude-code.svg` | `claudecode-color.svg` | [Lobe Icons source](https://github.com/lobehub/lobe-icons/blob/master/packages/static-svg/icons/claudecode-color.svg) |

These upstream links follow `master`. The bundled copies stay fixed until an explicit repository change.
No upstream revision was supplied with the downloaded files.

SHA-256 of the bundled SVGs:

```text
dd647b9eb41df5c3c477caae6b3fa3edf56fa07f0ea3ff8fcfec589a0eed67a6  codex.svg
a3326d58cfb2f832d29b0c9a4599f6669206d2a9081e61e8b101919256eaf11f  claude-code.svg
```

The collection's [MIT license](https://github.com/lobehub/lobe-icons/blob/master/LICENSE)
is included in `LobeIcons-LICENSE.txt` beside these files.
The provider names and logos identify their respective owners.

Bundle these files locally for offline access and predictable builds.
When updating an icon, review the SVG, source, license, and checksum together.

## Additional brand assets

The user supplied these SVGs on 2026-12-15. Bunlet bundles the original bytes under shorter filenames.
The Lobe Icons license above applies only to the Codex and Claude Code assets. No separate license was
included with these four files. The OpenCode suffix names the intended background.

| Bundled file | Supplied file | SHA-256 |
|---|---|---|
| `cursor.svg` | `General Logos/Cube/SVG/CUBE_25D.svg` | `b988bb319a68358fd4ba751ab3813e82c8bb04e6c2f2ed913889a9b621471b14` |
| `antigravity.svg` | `Google-Antigravity-Icon-Full-Color.svg` | `d775965ea1f8060538c15f758a3e22487317211fcb6051333b5e023f35aa726f` |
| `opencode-dark.svg` | `Logo Transparent/opencode-logo-transparent-dark.svg` | `502ff18efbef0432d8a702481669767c0738d744d18c45d6c3bd3b776d2d6a8e` |
| `opencode-light.svg` | `Logo Transparent/opencode-logo-transparent-light.svg` | `8fb1cffb7171c85d4c12a8219250f31a397e316b53e94ca14c171452eb3efed7` |
