# Reference island UI

This note makes the reference island's visible UI reproducible without the installed app.
It supports [decision 0017](../decisions/0017-match-reference-island-ui.md): Bunlet matches the reference's look while keeping its own behavior.
For the reference's architecture and provider behavior, see [reference adoption](reference-adoption.md).

## Source

- The installed reference app, version 0.1.25, `app.asar` SHA-256
  `25bf9e27fb025668d193f8323b5151bfbc37d62b2bd87bae8101cabf41f8e758`, for the island. Version 0.1.49 (SHA-256
  `9d16361a7b253901cc9c6189836fb8a6324784f7d8d6a4f1aadc8251fa3f2d86`) keeps the island's look. It changes the
  limits and defaults noted under [Widths](#widths) and [Triggers](#triggers), and the whole
  [Settings window](#settings-window), which describes 0.1.49.
- Read from the bundled renderer: `out/renderer/assets/island-DH0GYq24.js` (window and triggers),
  `island-DzP_CVFS.js` (pill and shape), `IslandPanel-DSRHjja3.js` (panel, rows, cards),
  `island-De4B4VoU.css` and `IslandPanel-CgVhWn8Q.css` (styles). Line numbers drift between versions; component names are stable.
- The source repository (its internal repository) is not readable by the user's account. No access was requested.
- No reference file is a build input. Its artwork, agent logo PNGs, ByteSans font and sounds are not copied (0017).

Values below are CSS pixels, which equal macOS points. Colors are given as the reference writes them.

## Palette and type

| Use | Value |
| --- | --- |
| Island fill | `#000` |
| Primary text | `#FFFFFF` or `rgba(255,255,255,0.9)` |
| Secondary text | `#D1D3DB` |
| Muted text and chips | `#9599A6` |
| Dim text (replies) | `#666B75`; activity `#646B77` |
| Chip background | `rgba(224,230,242,0.06)` |
| Card border | `1px rgba(224,226,242,0.16)` |
| Card fill | `rgba(224,230,242,0.04)`; card header `rgba(221,230,244,0.04)` with `1px rgba(224,226,242,0.1)` bottom border |
| Divider | `1px rgba(255,255,255,0.07)`, inset 18 |
| Attention label | `#FFD60A` |
| Completed label/badge | `#42E86B`; badge fill `rgba(66,232,107,0.12)` |
| Usage level | ≥80% used `#FF304B`, ≥50% `#FFC224`, else `#00F873` |
| Link | `#387BFF` |

Type is the system font (SF Pro Text), antialiased, with monospace (SF Mono) for tool names and code.
Common sizes: 13 semibold titles, 13 medium session titles, 12 for nearly everything else, 11 tooltips, 10 small badges.

Provider badge text/background colors: Claude `#DA7250`, Codex `#8EA1FF`; background is the same color at 16% opacity.

## Island window and shape

- One transparent window, 740 wide × 750 tall, centered under the notch. Pointer events pass through everywhere except the black shape.
- The shape is drawn by a clip path: a flat top that **flares outward** at both top corners (concave top radius),
  straight sides, and convex bottom corners.
  - Closed (pill): top radius 8, bottom radius 10, height = notch height (or menu bar height, else 24).
  - Open (panel): top radius 24, bottom radius 18, top inset 8, height = content height, at least notch height + 40.
  - The outer width is body width + 2 × min(top radius, bottom radius); the flare sits outside the body width.
- A strip as tall as the top radius and as wide as the outer shape sits behind the top edge so the shape joins the screen edge.
- Shadow: closed has a 1 px hairline `rgba(255,255,255,0.1)`; open has `0 8 8 rgba(0,0,0,0.35)`. Shadow changes over 0.3 s ease-out.

### Widths

- Notch width = the physical cutout width, or 126 without a notch.
- Pill body width = max(notch width, 126) + extra, capped at window width minus the flare:
  - With a notch: extra 72 when any session is visible, else 62.
  - Without a notch: idle 72; running 100; approval/question 108; completed 112.
- Panel body width = clamp(screen width × 0.46, 680, 740), capped the same way.
- Panel max height: default 540, user-adjustable 200–700 in 0.1.25 and 320–600 in 0.1.49. The window grows to max
  height + 32 for the shadow while open.
- 0.1.49 adds a maximum panel width (500–800, default 740) and a notch width adjustment that widens the closed pill by
  0–30.
- 0.1.50 (`0.1.50-hotfix.779b24d`) replaces the pill width on a notched screen with notch width + 56 + the notch width
  adjustment (-30 to 30, default 0), whether or not a session is visible. While it shows an update icon, the width is at
  least the notch + 96. On a 185-point notch that is 241 points normally and 281 with the update icon, which is the
  state in the 562-pixel 2× crop supplied on 2026-12-03.

### Motion

- Open: clip path animates over 0.26 s, `cubic-bezier(0.32, 0.02, 0.2, 1)`. Close: 0.24 s ease-out.
- Pill and panel layers cross-fade over 0.15 s; the hidden layer takes no input.
- "Pop" on new attention: whole island scales 1 → 1.04 → 1 over 0.28 s from top center.
- The window shrinks back to pill size 0.3 s after a close starts.

## Pill (closed state)

Left to right, 10 padding, 6 gap, full height:

1. **Phase icon** 28×28: idle (app logo), running, approval (also used for questions), completed.
   The dominant phase across sessions wins in this order: approval, question, running, completed.
   The icon is also the drag handle (see below).
2. **Label**, only when the screen has **no** notch (a notched Mac shows icon and count only):
   - no sessions: the app name, right-aligned;
   - approval/question: "Please note" in `#FFD60A`;
   - completed: "N Completed" in `#42E86B`;
   - running: "You: {latest prompt}" from the most recently updated running session, else its current activity, else "In Progress".
   12 semibold, 90% white, one line with ellipsis.
3. **Count** at the right edge: number of visible sessions, 12 semibold, hidden when zero.

## Triggers

- Hovering the pill for **200 ms** opens the panel (reason: hover). Leaving the open island for **300 ms** closes it.
  In 0.1.49 the user picks hover or click, and the hover wait is adjustable from 0 to 1.0 s (default 0.2 s).
- Clicking the pill opens the panel (reason: click).
- Dragging the pill icon **down more than 50** px detaches the pet: the island hides and the pet follows the pointer.
- A notification (approval, question, completion) opens the panel focused on that session and pops.
  Completion notifications auto-close after the "completion popup" duration (a setting); attention notifications that
  can be dismissed close after the same duration; an open follow-up editor cancels auto-close.
- Keyboard shortcuts (global, default modifier Control): toggle island `I`, collapse `Esc`, approve `Y`, reject `N`, always allow `A`,
  plus next/previous session and "jump to session".
- Clicking a session row jumps to its terminal and collapses the panel.
- On launch the reference runs one quick open/close warm-up cycle.

## Panel (open state)

Column, clipped to the max height:

1. **Usage row** — height = notch height, 18 horizontal padding, so it sits beside the physical notch.
   - Left: one cell per provider with limit data, 12 gap, separated by a faint `|` (`rgba(224,226,242,0.25)`).
     Cell: 12×12 provider logo, then `{window} {pct}% {reset}` — 12 medium, 70% white, tabular digits; the percentage is colored by level.
   - Hovering a cell shows an **immediate** popup 4 below it: `rgba(40,40,40,0.96)`, 6 radius, 6×10 padding, 11 text,
     one line per window: "{window} used {pct}%, resets in {time}".
   - Right (12 gap): status icons (16×16 with a 6 px orange `#FF8C00` badge for a disconnected service), sound toggle,
     clear-sessions button (visible when sessions exist), settings button. Icon buttons are 16×16, 50% white, 6 radius, hover 85% white on 8% white.
2. **Divider.**
3. **Session list** — 16 padding, **24 gap between sessions**, vertical scroll with a 4 px thin scrollbar.
   Empty state: centered 40×40 app logo and "No sessions" (11, 90% white), 28×18 padding.
   Each session is a column (12 gap): session row, optional subagent list, then the actionable card or follow-up editor (8 gap).

### Session row

Row, 8 gap, 18 radius; the whole row is clickable.

- **Phase icon** 32×32 on the left (same four icons as the pill).
- **Body** (column, 2 gap):
  - **Headline** (space-between, 8 gap):
    - Left: provider badge (12 regular, 0×4 padding, 4 radius, provider color on 16% fill) and **title**
      (13 medium, white, one line, ellipsis — the project folder name).
    - Right meta (8 gap): remote badge when remote; **terminal app** chip; **elapsed** chip; "💬 Follow up" chip when allowed;
      delete button (hidden until row hover, 14×14, 30% white).
      Chips: 12 regular, `#9599A6` on `rgba(224,230,242,0.06)`, 0×4 padding, 4 radius, tabular digits for time.
  - **Prompt line**: "You: {latest prompt}" — 12, `#9599A6`, one line, ellipsis.
  - **Activity line**: current activity, else last assistant message — 12, `#646B77`, one line, ellipsis.
  - In the active (focused) row, prompt and activity lines brighten to `#D1D3DD`.
  - Paths under the session's working directory are shown relative to it.
- Elapsed format: `45s`, `3m`, `3m07s`, `1h`, `1h05m`. The reference measures from session creation and ticks each second until completed.

### Cards

All cards use the card border/fill from the palette. Headers are 5×8 padding with the header fill and divider.

- **Approval**: column, 10 gap. Box with a monospace tool-name header (12, `#D1D3DB`) and request details or a code diff.
  Button row (8 gap, equal widths, 5×6 padding, 4 radius, 12 medium):
  Deny `#D1D3DB` on 8% white · Allow `#0C0C0D` on `#DADDE5` · Always allow `#0C0C0D` on `#11BEF3` (only when offered) ·
  "Jump to terminal" `#F5F7FF` on 14% white for terminal-only requests. Each button shows its shortcut key in a small
  dimmed chip after the label.
- **Question**: column, 12 gap. Box with header "{n} questions" and title rows; options are 18 high with a radio/check mark,
  selected label `#D1D3DB`; optional custom-text field. Actions: Submit (fills, 24 high, 6 radius, black on `#D8DDE7`) and
  Cancel (80 wide, outlined, `#9599A6`).
- **Completion**: column, 8 gap. Box (6 radius) with a header "Completed" (12, `#D1D3DB`) and the prompt (42% white, ellipsis);
  content up to 200 high, scrolling, with the last assistant message rendered as Markdown (12/16, `#D1D3DB`).
  Optional green "Completed" badge. Actions reuse approval button styles with 6 radius (Follow up, Jump).
- **Plan confirmation**: 12 padding, 8 radius, 5% white fill; plan text and choices; Submit in indigo `rgba(99,102,241,0.9)`.
- **Follow-up editor**: borderless text area 40–76 high, `#EEEEEE` text, Cancel (12, `#9599A6`) and a send button;
  Escape cancels, Command-Return sends, errors stay visible.

## How Bunlet applies this

| Reference element | Bunlet |
| --- | --- |
| Window, shape, sizes, timings, colors, type | Same values, drawn with SwiftUI/AppKit |
| Phase icons, app logo, provider logos | Bunlet's own icons at the same sizes. Row badges show the bundled Codex and Claude logos, and Cursor's is text only; the idle logo and menu bar icon are the SF Symbols hare |
| Pill label and count | Same, with Bunlet's app name |
| Usage percentage | Percent **left** ([D6](../DECISIONS.md#d6-show-allowance-as-percent-left-not-percent-used)); color levels mirror the reference's (≤20% left red, ≤50% yellow) |
| Usage hover popup | Same, per [0018](../decisions/0018-restore-usage-hover-details.md) |
| Prompt and activity lines | Short previews per [0019](../decisions/0019-show-prompt-and-reply-previews.md); activity shows the last reply |
| Terminal app chip | Names the terminal or installed app, or tmux. Unknown hosts show no chip |
| Elapsed chip | Bunlet times the current prompt turn, from `UserPromptSubmit` to `Stop` |
| Status word | Only failed (red) and ended show a word. Neither app has an unknown state ([0035](../decisions/0035-remove-the-unknown-session-state.md)) |
| Session order and visibility | Confirmed requests first. Listing follows the reference's rules ([0032](../decisions/0032-list-sessions-like-the-reference.md)), but waiting requests are never removed |
| Approval/question buttons | Only for verified local channels: Claude, and Codex when **Approve in** is Bunlet. Otherwise the card shows "Jump to terminal" guidance |
| Always allow | Shown when Claude sends permission suggestions. Plan confirmation is omitted |
| Follow-up | Claude's Stop-hook reply window first, then typed only into an Otty or tmux pane ([0025](../decisions/0025-adopt-more-reference-behavior.md)) |
| Subagents, token totals | A subagent count under the session, and today's Claude Code and Codex tokens on the right of the top row while counting is on |
| Sound toggle | Between Clear all and Settings |
| Remote badge, update tag, SSH/cloud status | Omitted |
| Shortcuts | Seven rebindable shortcuts, and Esc collapses |
| Drag pill down to detach pet | Same 50-point threshold; the pet follows the pointer and the island hides. Releasing over the pill docks it: the pet window hides and the island returns. Show Pet brings it back to its last desktop spot. Without Notch the pet always stays on the desktop |
| Warm-up open/close on launch | Omitted |

## Settings window

Source: the 0.1.49 settings renderer and stylesheet, and the user's screenshot of its General page (dark mode,
2026-11-30). Colors are the dark theme's design tokens. Sizes are points.

### Shell

- **Window:** two columns with no divider line. The traffic-light buttons sit over the sidebar in a 64-high empty strip.
  The content column has a 40-high drag strip above the page title.
- **Sidebar:** 190 wide, fill `#E0E6F2` at 4% (`rgba(224,230,242,0.04)`) over the window background, 12 horizontal
  padding. Groups are 12 apart.
- **Section header:** 11 medium, `#666B75`, 8 left padding, 8 below. Normal case, no letter spacing.
- **Item:** 32 high, 8 horizontal padding, 4 between items. A 16×16 line icon in a 28-wide slot, colored `#DADCE1`, then
  the label at 13 regular (line height 20) in `#EEEEEE`. The selected item has a `#E0E6F2` 6% fill with rounded corners
  and a medium label. There is no accent color. A small status capsule (11 medium, 1×5 padding, 6 radius) can follow the
  label: green for connected, yellow for connecting, red for disconnected, blue for an update. A 4-point red dot marks a
  page that needs attention.
- **Icons:** gear (General), smiling face (Agents), cube (Model service), paper plane (notify), toolbox (Skills),
  monitor (Display), cat (Pets and icons), bell (Sound), keyboard (Shortcuts), database (Data collection), RSS waves
  (Remote SSH), bar chart (Statistics), info circle (About).
- **Content:** fill `#E0E6F2` at 6% with a soft `0 0 4 rgba(0,0,0,0.15)` shadow against the sidebar. 24 horizontal
  padding, 24 bottom, stable scrollbar gutter.
- **Page title:** 22 semibold, line height 30, `#EEEEEE`, 16 below.

### Groups and rows

- **Group heading:** about 15 regular, `#9599A6`, above its card. Groups are 24 apart.
- **Card:** 10 radius, fill `#141517` in the token set. In the screenshot cards read a little lighter than the content
  behind them.
- **Row:** 12 inset on each side, 12 vertical padding, 14 between text and control. A plain switch row is about 52 to
  60 high, a row with a subtitle about 60.
  Title 13 regular, `#EEEEEE`. Subtitle 11 regular, line height 16, `#666B75`, 2 below the title. In the screenshot
  subtitles read lighter, close to `#9599A6`.
- **Divider:** 1 point `#242428` under every row except the last, inset with the row.
- **Controls:** a switch (blue when on), a dark pop-up field with a chevron ("English"), a two-option segmented control
  with a lighter selected segment ("Hover" / "click"), a slider with its value to the right ("0.2s", "540px"), plain
  text buttons ("Remove", "Quit", "Reset", "Open folder") and blue links (`#25B6FF`).

### Pages

- **General:** System (Launch at login; Language). Expand (Panel expanded interaction: Hover or click, "Panel opens on
  hover by default; you can switch to click to open"; Hover delay 0–1.0 s, step 0.1, default 0.2, shown only with
  Hover, "Adjust wait time of expanded panel after hover"). Visibility (Always hide, "Keep Flux Island hidden; hover to
  reveal it"; Hide in full screen, default on, "On non-notch displays, … auto-hides in full screen when the menu bar is
  hidden; hover to reveal it"; Auto-hide at idle, default off, "The Agent auto-hides after 1 minute of inactivity and
  reappears when there's activity"). Remove all automatic configurations (a confirmation explains that every CLI's
  hooks are removed and its switch turned off). Quit ("Close all windows and quit the app").
- **Agents:** local agents with a status and switch, an approval mode per agent (approve in the island, in the
  terminal, or auto-approve), and a diagnosis panel. Cloud agents and model services follow.
- **notify:** Panel Notifications (Follow the system Do Not Disturb mode, with a permission status and Open System
  Settings / Refresh; Do not disturb during Lark meetings). Behavior (Expand panel when a session ends; Expand when
  action is needed; Auto-dismiss after, "Duration for completion and warning alerts. Press Esc to dismiss"; Focus-aware
  suppression; Haptic feedback; Auto-collapse on mouse leave; Auto-clean idle sessions, 30 minutes to 7 days).
- **Display:** Island location (Main display or Auto, following the foreground app; the current main display with
  Modify). Panel size, with Reset (Maximum panel height 320–600, default 540; Maximum panel width 500–800, default 740).
  Notch size (Notch width, 0–30 added to the closed width). Top info items (one switch each: Claude Code subscription,
  Codex subscription, token count, sound icon, SSH status, login alerts, skills updates, update icon).
- **Pets and icons:** Pet size 50–150%; show or hide pet shortcut; custom pet folder; pet market; Dynamic Island Icon
  (custom idle, running, attention and completed icons, square PNG or SVG up to 512 KB, Reset All).
  A later Pets and icons screenshot shows the desktop pet switch above the size slider. An illustrated guide explains
  dragging the icon onto the desktop, clicking the pet three times to dock it, and dragging the pet back to the island.
  The Custom pet row below it offers Open folder and the pet market. Bunlet’s comparable controls use a switch,
  a description of its drag gestures, and local artwork imports.
- **Sound:** Enable sound effects; volume; per-event switches; custom sound effects folder.
- **Lark:** "notification settings" with one switch, "Reply via Lark when the screen is locked", subtitle "When the
  screen is locked, the Agent's approval requests and questions are forwarded through the Lark bot, and you can respond
  directly in Lark", and a third gray line "Supported: TRAE CLI, Claude Code, Codex". Linking needs a sign-in.
- **Shortcuts:** modifier key; global shortcuts (switch panel, from anywhere, arrows to move and Enter to jump); panel
  shortcuts (collapse, approve, reject, always allow, go to terminal, switch session), each with key recording,
  conflict and invalid-key warnings, and Reset.
- **Statistics** and **About** sit under the "Flux" header.

### What Bunlet adopts

[Decision 0037](../decisions/0037-revamp-settings-to-match-reference-0-1-49.md) adopts the shell, group and row style
above with native SwiftUI controls and SF Symbols, and this page order: General, Agents, Notifications, Display, Pets
and Icons, Sound; "Advanced": Shortcuts, Statistics; "Bunlet": About. Bunlet has no account row, Language, Model
service, Skills, Extensions, Lark, Data collection or Remote SSH page. Its Pets and Icons page holds only the pet, with
no custom island icons.

## Pet and pet panel

- The reference's pet is its own transparent window. A speech bubble above the pet shows a short colored status; clicking it toggles the panel.
- The panel is a separate window 400 wide, up to 400 tall, opening above the pet or below when there is no room.
  Fill `rgba(18,19,20,0.9)`, 1 px light border, shadow `0 16 48 rgba(0,0,0,0.35)`. It lists the same session rows and actionable
  cards as the island; clicking a row jumps to the terminal. Empty state: centered "No sessions" at 45% white.

The reference ships a default pet that users replace by dropping a same-named PNG into a folder. Bunlet also ships a default,
its own white lionhead rabbit; Pets and Icons → Desktop Pet → Choose Image… (or a sprite sheet or pack) replaces it. The pet is part of the app ([0020](../decisions/0020-one-app-with-pet-mode.md)): it docks in the island
and comes out by dragging the pill down or with Show Pet. Its bubble shows the existing mood label (attention yellow,
response ready green, failed red).
