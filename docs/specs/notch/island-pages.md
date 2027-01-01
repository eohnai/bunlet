# Island pages

Swipe or click between Sessions, [Tokens](token-page.md), [System](system-graphs.md) and [Keep Awake](keep-awake.md).
The timer button in the open header returns to an active run.

## Behavior

The [island](session-island.md) keeps its window, header and rules for opening and closing.

Place a compact navigation row below the camera. Put a previous arrow and a next arrow around the page names.
Show Sessions, Tokens, System and Keep Awake in that order.
Move the underline with the pages. Give each arrow a native label naming its destination.
Disable the outward arrow at each end. Keep the controls fixed while the body scrolls.
Draw one divider below them for all pages.

Every page fills the same **Panel height**, so changing pages never resizes the island. Use 16-point side margins.
Content that does not fit scrolls. Fade the bottom edge while more than blank padding is below it.
Center the empty Sessions message. Start other content at the top.

Use the [island type and colors](session-island.md#interface-direction). At 500 points, reduce spacing before shortening labels.
Keep focus rings visible. Use a solid background with Reduce Transparency.
Keep [quota bars](allowance-strip.md) in the header on every page.

### System page

On System, show CPU and GPU utilization and RAM used as percentages.
Show used and total RAM in GiB. The [graphs](system-graphs.md) cover the last minute. Use the [existing readings](../telemetry/statistics.md#behavior).
Readings continue while the island is closed and the Mac is awake.
Leave the Statistics sampling switch unchanged. Show "Measuring…" during startup and a dash for missing values.

## Input and interruptions

- Open on Sessions. Preserve its scroll position, selection and groups during page changes.
- A horizontal two-finger gesture moves the body with the fingers. Leave vertical scrolling and pet dragging alone.
  Lock direction once intent is clear. Use distance and release speed to settle by at most one page.
  Resist at either end. Ignore trailing momentum after settling.
- Reverse from the current position and speed. With Reduce Motion, change pages without sliding or bouncing.
- Highlight on press. Activate on release inside the control. Support Tab and Space.
  Left and Right change pages only when the navigation row has keyboard focus.
  Never take focus on hover. Disable hidden row actions and shortcuts.
- Open Sessions explicitly returns to Sessions. When an eligible approval or question opens the panel, cancel unfinished navigation and show Sessions.
  Never redirect a pending click to an approval. Preserve an active answer and its draft.
  Keep [alert suppression](attention.md) intact. A completion alone leaves an open utility page in place.
- Hide navigation during [Answer](session-island.md#behavior). Escape follows the existing editor and panel rules.

## Decisions

- **Share the slide position with the underline.** Smooth recent trackpad speed over 35 ms so one final event has less influence.
  Project 140 ms ahead and change pages at 32% of the width. A paused drag uses distance alone.
  Start the spring with the release speed and resume interrupted drags at the visible position. (2026-12-28)
- **Keep one height on every page.** The island used to resize after the slide, which was a second movement once the page
  had landed. The cost is empty space below a short session list. This replaces holding the height through the slide
  and letting the selected page set it. Keep the outgoing content visible until the slide finishes. (2027-01-01)
- **Fade the bottom edge when more is below.** With a fixed height, a page can end on a full row and look complete. (2027-01-01)

- **Share one monitor between System and Statistics.** This avoids duplicate sampling. Readings were limited to visible
  pages until [continuous sampling](system-graphs.md#decisions) replaced that on 2027-01-01. (2026-12-26)

- **Use one island with swipe and click navigation.** Both inputs reach the same pages. A separate window would require another focus and dismissal policy. (2026-12-23)
- **Put Tokens second.** One swipe from Sessions shows agent usage. System follows Tokens. (2026-12-24)
- **Keep page selection in `NotchWindowState`.** The question editor stays independent so page changes cannot replace a draft.
  Keep Sessions mounted to preserve scroll position. (2026-12-24)
- **Use named buttons.** Users can jump directly to a page without guessing its position. (2026-12-24)

## Done when

On a Mac, open the island with a long session list. Swipe to Tokens, reverse halfway and scroll vertically.
The list keeps its position. Clicking Tokens shows usage or the counting preference without moving focus from the terminal.
Closing the island resets the page to Sessions and the Tokens period to Today.

## Open work

### Verification

- [ ] Verify keyboard focus at 500 and 800 points. Check trackpad reversal, vertical scrolling and momentum on a Mac.
- [ ] Check live alert interruption during a click, hidden shortcuts and question draft protection.
- [ ] Run the Mac checks with normal and reduced motion. Check both appearances and Reduce Transparency.
