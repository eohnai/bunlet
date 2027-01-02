---
summary: A pill around the camera notch that opens into a panel listing agent sessions, without taking keyboard focus.
---

# Session island

## Behavior

One transparent window sits at the top center of the notched screen. It is 760 points wide, or wider when the maximum
panel width needs more room, up to the screen's width. Only the black shape
inside it takes the pointer. `IslandGeometry` computes the frame.

- **Closed:** a pill as tall as the notch with Bunlet's Holland Lop phase mark, the session count, and a label on screens without a
  notch. On a notched screen it reaches up to 1 pt below the safe area, to hide the step where the cutout meets the
  sides. Edges align to display pixels at the screen's backing scale. On a notched screen the body is 56 points
  wider than the notch, with or without sessions: 241 points on a 185-point notch and 235 on a 179-point one. The top
  flares sit outside the body. **Notch width** adds 0 to 30 points and defaults to 0. Saved values are kept.
- **Opening and closing motion:** the island morphs with velocity-preserving SwiftUI springs (critically damped
  on open and close, so the outline never overshoots) with top-anchored content reveal, falling back to opacity transitions under
  Reduce Motion. Clicking the pill opens the panel. With **Open by** set to Hover (the default), resting the pointer on
  the pill for the **Hover delay** (0.2 seconds by default) opens it too.
- **Closing:** a click anywhere outside the island closes it, whether **Open by** is Hover or Click. This includes clicks
  in other apps, in Settings and on the island's transparent corners. A click while typing closes it too, and the
  unsent reply text stays as a draft. With **Collapse when the pointer leaves** on, leaving for 300 ms closes it unless
  a text field is being edited. Keyboard focus alone, as after **Open Sessions**, does not count as typing. Escape
  collapses it while the island has keyboard focus.
- **Open:** the panel is as wide as **Maximum panel width** (724 points by default, 500 to 800) and as tall as **Panel height** (280 points by
  default, 200 to 700) on [every page](island-pages.md#decisions). A saved height wins.
  The header's left side holds the quota badges. The right side holds the session menu, sound and Settings.
  Empty sides keep their width.
- **Pages.** [Swipe or click](island-pages.md#decisions) between Sessions, [Tokens](token-page.md), [System](system-graphs.md) and [Keep Awake](keep-awake.md).
  The question editor hides page controls.
- **Session quotas.** Under **Island & Display → Session quotas**, turn **Show quota bars** on or off.
  Choose agents, reorder them and select percent left or used. Show quota pace to compare usage with elapsed time.
  [Quota badges](allowance-strip.md#decisions) sit in the header on every page. They hide when empty.
  Token totals, cost and speed appear on Tokens. CPU, GPU and RAM readings appear on System.
- **Alerts:** new approvals, questions and completions open the panel without taking focus. Completions, and requests
  with no local reply channel, close after the reminder duration (5 seconds by default) unless the pointer is inside or
  a text field is being edited. A completion does not open the panel
  while another listed session waits for an answer. App-level suppression applies when the session's own app
  is in front. [Alert rules, snoozing and macOS Focus](attention.md) can silence other interruptions.
- **Pet:** dragging the closed pill downward stretches the pill 1:1 with progressive rubber-band resistance while the
  rabbit mark shifts downward; crossing 50 points fires an alignment haptic (when haptics are on) and pulls the pet out.
  Dragging the detached pet back over the notch shows a subtle dock-target highlight on the closed pill before drop.

**Hiding** ([0037](../settings/settings.md#decisions)). An open island is always
shown. A closed island can be hidden in two ways:

- **Hide when no sessions** removes it while no session is listed. Nothing reveals it.
- **Always hide**, **Hide in fullscreen** (while the front app is fullscreen on the island's display) and
  **Auto-hide at idle** hide it until the pointer rests on its spot for 200 ms. That reveals the closed pill, which
  hides again when the pointer leaves.
  - **Auto-hide at idle** counts one quiet minute from the last accepted event, or from launch. It never hides the
    island while a listed session waits for an approval or answer, and the next event shows it again.
  - Under **Always hide**, alerts do not open the panel on their own unless the pointer has revealed the island.
    **Open Sessions** in the menu bar still opens it.

**Which sessions are listed** ([0032](#decisions)). A session waiting for
an approval or answer is always listed. Otherwise an ended session leaves at once, an idle session stays out until its
first accepted prompt, and any session quiet longer than **Clear quiet sessions after** (7 days by default)
leaves. Hovering a row shows a bin icon that removes it from the list. Removed rows stay hidden until the session
reports new activity. A removed row's request stays open. Hiding, the pet panel and the pet's mood use the complete listed set.

**Session view options.** The open island groups rows by their reported working directory across agents. Headers show the
folder name and session count. Hovering the header shows the path. Sessions without a directory share **Project not
observed**. Use the list menu to group by project or agent, switch to a flat list or clear
all sessions. Bunlet remembers the grouping choice across launches. Groups appear in the
order of their first session. Within each group, and across the flat list, sessions follow the order below.

Click a group header to collapse or expand it. The group keeps its count when collapsed. The closed pill count,
**Hide when no sessions** and **Clear all sessions** include collapsed sessions. Selection uses only rows
shown in the current layout. Switching to flat mode shows every listed row.
Returning to grouped mode restores the collapsed projects for this run. A new approval or question expands its
project and agent groups, even when automatic panel opening is off. A user can collapse it again while the request is pending.
Another request in that project expands it again. Ordinary updates and completions leave the group as chosen.

**Settings → Statistics → Developer** contains [builds and reviews](developer-status.md) and service health.

**Check service status** requests the public status summaries from status.openai.com and status.claude.com on
each click. The time is the local check time. Results cover each service as a whole. A failed check shows
Unavailable. The requests carry no session data, cookies or account credentials.

**Order.** Sessions in pinned projects come first, even above a request in another project. Within the pinned and the
other sessions:

1. Sessions waiting for an approval or answer. The one that has waited longest is on top, and it keeps its place until
   nothing in it waits.
2. All others, by their latest prompt, newest first. Working and finishing do not move a session.

**Pins.** A pin belongs to a project, which is the exact working directory its group shows. Hover a project header and
click the pin, or use **Pin project** in a row's menu or details. Later chats in that project are pinned too. The
header keeps its pin visible. Flat and agent lists show the pin on each row. Sessions without a directory have no pin.
Pins are shared with the desktop monitor and stay until you remove them, including after Bunlet quits.
In the agent layout, an agent with a pinned project moves up with all its sessions.

There is no unknown state ([0035](../sessions/session-state.md#decisions)). The selected session stays selected while updates arrive.
An alert selects its session, unless the selected one still waits for an answer in the open island. When its row leaves, the first
row shown in the panel is selected. With every group collapsed, there is no selection.

## Requirements

- Each hover-open or leave-to-close delay belongs to the pointer visit that scheduled it. Re-entry cancels a
  pending close and notification reminder. A leave timer checks again for active text editing when it fires.
- Pressing the closed pill to drag, hiding it for the pet, sleep and stopping the panel invalidate its pending hover
  timer. Changing the open mode or delay re-evaluates the current pointer position. An outside press closes the
  panel with focus restoration disabled so the clicked app receives keyboard input. [Hover timing](#decisions)
- An alert that opens the island, or arrives while it is open, restarts the reminder. A request that can be answered in
  Bunlet ends the reminder and stays open. Pointer entry, opening or closing the island by hand, sleep, hiding for the
  pet and stopping the panel also end it. A settings change leaves it running. [Hover timing](#decisions)
- A verified, unanswered Claude request can briefly reopen the closed island once after five minutes.
  The selected row says “Claude is still waiting for your answer.” The reminder uses the normal alert
  duration, makes no sound and respects session quiet settings, automatic expansion and shared macOS Focus.
  Skip it while the island is open. Keep the pending indicator until the session changes.
  See [question timing](../actions/local-responses.md#decisions).
- New alerts never take keyboard focus. Open Sessions and Answer can take focus.
- **Answer** replaces the header, badges and pages with one scrollable question and fixed navigation. The editor
  keeps the session list width and uses up to 500 points of height. The panel height preference is unchanged.
  Hover and alert timers cannot close the editor.
  Number keys and Return become available only when the island is the key window and the user is outside
  text entry. If another app holds focus, **Enable keyboard** requests it and number hints stay hidden until
  macOS confirms focus. Escape returns to sessions. An outside click still collapses.
- Transparent areas pass clicks through to the windows below.
- Sessions without terminal metadata are listed normally.
- Views render store snapshots through `NotchPresentation`. Session meaning stays in the store.

## Open work

- [ ] Check on a Mac: while one approval waits, start another in a second project. It appears below the first.
- [ ] Check on a Mac: pin a project from its header, quit and reopen Bunlet. The project is still on top.
- [ ] Decide whether an alert should scroll to its row. A request below the pinned projects can open out of view.
- [ ] Check on a Mac: click where the island appears as an approval opens it. Nothing is approved.
- [ ] Check on screen: a completion closes after the reminder, moving the pointer onto the island keeps it open, and an
  approval that can be answered in Bunlet stays open.
- [ ] Check on screen: click-through at transparent corners, keyboard expansion and focus during notification-open.
- [ ] Check on screen: a click outside closes the island with **Open by** set to Click, and leaving closes it after
  **Open Sessions**.
- [ ] Check on screen: the closed pill's height on the 13-inch MacBook Air and with an auto-hidden menu bar.
- [ ] Check on screen: response-ready, failed and ended states, and the listing rules from decision 0032.
- [ ] Check on screen: clicks just outside the wider open island's left and right edges reach the app underneath.
- [ ] Check on screen: Click opening, changing the hover delay, revealing a hidden island, auto-hide at idle, panel widths
  from 500 to 800 and notch widths from 0 to 30.

## Decisions

- **Tell states apart by the rabbit's eyes and ears, not only by color.** Idle, working and ready used one shape, which
  is hard to read at a glance or without full color vision. Separate icons per state lost because they would drop the
  one recognizable silhouette. The cost is that the eyes are small at 20 points. (2027-01-03)
- **Remove the alert dot.** Its black ring cut into the right ear, so the rabbit looked lopsided. Color and lifted ears
  already show the state. The lifted-ear rabbit also moved down to stay level with the others. (2027-01-03)
- **Show a failed turn on the closed island.** It looked the same as a ready response, so the user learned about the error
  only after opening the island. The red rabbit shows when no session waits or works. It stays until the next prompt or
  until the session leaves the list. This extends 0030. (2027-01-03)
- **Remove the keyboard shortcuts.** Bunlet took keys such as `⌃Y` and `⌃N` from every app, so typing elsewhere could
  answer a request. Every two-key choice tested conflicts with text editing, zsh or Apple's standard shortcuts, and
  `⌃⌥` needs three keys. The user does not need shortcuts. The cost is that approvals need the pointer. This removes the
  shortcuts of [0021 and 0022](../settings/settings.md#decisions). (2027-01-02)
- **Put pinned projects above everything.** The user wants a pin to win over any other rule, including requests. The cost
  is that a request in another project can need a scroll, and that its buttons can move when a pinned project gains a
  row or a request. (2027-01-02)
- **Pin projects, not sessions.** Sessions come and go, so a session pin had to be set again for each new chat. A project
  pin covers later chats, keeps the project in one group and can be saved. This replaces session pins. The cost is that
  one chat cannot be pinned alone. (2027-01-02)
- **Order the other sessions by the latest prompt.** Finished sessions used to go above working ones, with ties broken by
  agent and session ID. A chat the user had just prompted dropped to the bottom. The cost is that finished replies are
  no longer together. Ordering by last activity was rejected because rows would move with every tool. (2027-01-02)
- **Keep waiting sessions in the order they asked.** They were sorted by agent and session ID, and pins came first. A new
  request could appear above a row the user was about to answer and put its **Allow once** under the pointer. The cost is
  that a new or pinned request can need a scroll. **Limit:** rows can still move when a project group or session higher in
  the list gains a request. (2027-01-02)
- **Ignore presses for 0.4 seconds after an alert opens the island.** A press meant for the window below could land on
  **Allow once**. An island the user opens responds at once. (2027-01-02)
- **Keep the selection on a request being read.** A new request used to move the selection away. (2027-01-02)
- **Use pastel blue for the app icon.** The lighter background gives the rabbit a softer appearance.
  Use darker blue eyes so they stay visible at small sizes. This replaces the cocoa background chosen on 2026-12-26. (2026-12-28)

- **Size the menu bar rabbit by its visible height.** The 19-point template uses the margins in the artwork.
  The previous 17-point template added padding that made the rabbit look smaller than nearby icons. (2026-12-28)
  Center the visible rabbit in the template. The artwork has more room below it, which placed the rabbit
  about 0.75 points above nearby icons. (2026-12-31)

- **Use the White Holland Lop for the app icon and interface.** Matching the [built-in pet](../pets/pet.md#decisions)
  gives Bunlet one recognizable silhouette. The [pastel blue icon](#brand) replaced the original cocoa background on 2026-12-28.
  At 16 and 32 pixels, omit the nose and mouth to keep the eyes clear. (2026-12-26)

- **Reuse the island window for questions.** Showing the editor can precede macOS keyboard activation, so the panel delegate controls shortcut availability. A shared container measures the active page so a departing question cannot shrink the background behind the list. Both pages use one width and clip to the animated island outline. Keep focus and hit testing in the panel controller. Track the
  destination separately from text editing because reading options also needs protection from timers.
  See [question consent and delivery](../actions/local-responses.md#decisions).

- **Keep one visible order.** Project and agent groups share the same selection and pin set as the flat
  list. Preserve the previous flat or project preference on upgrade. Pending work used to stay ahead of pins. [Pinned projects](#decisions) now come first. (revised 2027-01-02)
- **Open without overshoot.** The island opens on hover or click, so no gesture carries speed into the movement.
  Keep overshoot for movement that follows a flick. (2027-01-01)
- **Use an exact panel height.** The setting was a maximum. Saved values stay, so a tall saved height now applies with a
  short list too. A maximum would let the island resize between pages. (2027-01-01)
- **Show only quotas beside the sessions.** The [other pages](island-pages.md) already show tokens and Mac activity.
  Removing the header count and repeated readings leaves space for sessions. Quotas still show subscription limits.
  This replaces the mixed activity bar and its presets. Quotas [moved to the header](allowance-strip.md#decisions)
  on 2027-01-01. (2026-12-28)
- **Use a shared system type scale.** Project titles use 13 points, readings and previews 12, supporting labels 11.
  Tabular numerals keep timers and measurements steady without changing the typeface of words.

- **Add 56 points to the notch width when closed.** The icon needs 26 of the 28 points on its side. (2026-12-03)
- **0017. Keep the pill, panel, Settings and pet in the native app.** This preserves the tested Swift behavior.
  The [interface direction](#interface-direction) replaced the original styling on 2026-12-10. (2026-11-12)
- **0030. Keep waiting requests visible, scope focus suppression to the session's app, show failures and let users
  remove rows.** A completion can cover an unanswered request, and an unrelated frontmost app should not silence it.
  Failed turns need their own red state. (2026-11-24)
- **0032. Keep waiting requests visible during the seven-day cleanup.** Removing a quiet session with a pending
  request would hide a question the user still needs to answer. (2026-11-25)
- **0044. Group app files by feature and use a plain Swift state machine for hover-open and leave-to-close.** Timer
  events and identities let tests cover re-entry without a window or real delays. One AppKit controller owns window
  effects. Review other timing flows separately. (2026-12-04)
- **Put closing after an alert in the same state machine, `IslandTiming`.** Pointer entry already ended the reminder, so
  the two flows share their inputs and need one order of events. (2026-12-04)
- **Keep a user-opened island open when an alert arrives.** The controller records whether an alert or the user opened
  the island. Only an island an alert opened closes after a reminder, including after later alerts; pointing at it
  does not make it the user's, and opening it by hand does. Closing a panel the user explicitly opened was surprising
  in click mode and after Open Sessions. Inferring the opener from whether the island was already open was rejected:
  an island opened for a request answered here would never close again. (2026-12-11)
- **Keep hover reveal and idle hiding outside `IslandTiming`.** Idle hiding already lives as a pure calculation in
  `IslandVisibility.idleTimeRemaining`, and hover reveal depends on closed-pill pointer hit-testing in
  `NotchPanelController`. Moving them into `IslandTiming` would widen its inputs and effects without removing
  duplication. (2026-12-11)
- **0025. Enable opening on turn completion by default.** Use the existing reminder duration.
  A completed turn can need attention. `SessionEnd` never opens the island. (2026-11-16)

See [Settings decisions](../settings/settings.md#decisions) for the width and visibility controls.

## Interface direction

The [island](#decisions) and [Settings](../settings/settings.md#decisions)
use Bunlet's Warm Hardware Companion design.

### Session and quota states

- Give each session state a distinct appearance and a native label. Omit Unknown.
- Show quota pace inline. Keep the session list visible on hover. Missing data must never look like zero remaining.
- Show monitoring, hook connection, health checks and session activity separately.
  An agent can be connected without an active session.
- Show only actions the channel supports. Tell users when they need to reply in the terminal.

### Layout and motion

- Use `#000` around the notch. Use warm obsidian and stone ivory inside, with WCAG AA contrast or better.
  Use warm accent colors to indicate state.
- Support Light and Dark appearances in Settings. Use native `.sidebar` material and grouped cards.
  Open agent details directly from the agent row. Respect Reduce Transparency.
- Preserve velocity when reversing a SwiftUI spring during island or pet panel movement.
  Match the pull distance 1:1 before the pet detaches. Highlight the dock target on return.
  Tie trackpad feedback to the action. Respect Reduce Motion.
- Keep project headings close to compact rows. Distinguish hover from selection.
  Show a summary of tool inputs and let users expand the raw JSON.
  Distinguish primary, secondary and deny buttons.
  New events must leave keyboard focus in place.

### Brand

The app icon shows an ivory Holland Lop with blue eyes and a pink nose on pastel blue (`#A8DDF7`). The menu bar and Settings use a monochrome version.
The closed pill, session rows and empty state use the same silhouette. Idle is ivory, working is blue and response-ready is green.
A failed turn is red. The rabbit closes its eyes when idle and smiles when a response is ready. It lifts both ears for
attention and lowers its right ear for failure. See [session colors and alerts](session-cards.md).
The [desktop pet](../pets/pet.md#decisions) is the animated White Holland Lop.

### How to review UI changes

Use the Impeccable skill in Operate mode. Check whether users can identify the state and finish the task with familiar controls.
Review the design against Apple's Human Interface Guidelines and *Designing Fluid Interfaces*.
Keep native labels, keyboard controls and focus behavior. Check Reduce Motion and Reduce Transparency.
The user excludes VoiceOver testing from acceptance.
