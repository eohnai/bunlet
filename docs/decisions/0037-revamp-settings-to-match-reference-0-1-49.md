# 0037: Revamp Settings to match the reference island 0.1.49

- Status: accepted
- Date: 2026-11-30
- Amends: [0021](0021-settings-scope.md), [0022](0022-close-reference-settings-gaps.md)

## Context

The user updated the reference island to 0.1.49, supplied a screenshot of its General page and asked for Bunlet's
Settings to be revamped to match. They also asked which features Bunlet lacks. The comparison is in
[reference adoption](../notes/reference-adoption.md#what-changed-in-0149), and the new layout is in
[reference UI](../notes/reference-ui.md#settings-window).

The 0.1.49 Settings window is quieter than 0.1.25: line icons instead of emoji, a gray selected item instead of a blue
one, normal-case section headers and smaller type. Its behavior rows moved to a new notification page, pet settings to
their own page, and panel size to Display. It also adds settings that change daily use: hover or click to open, a hover
delay, auto-hide at idle, a maximum panel width, a notch width and a Quit row.

On 2026-11-30 the user reviewed the proposed task list and asked for the docs to be updated first. That task list
included the restyle, the page changes and the settings below, and left the other gaps out.

## Options

- **Restyle only:** new look, same pages and settings. Least work, but the pages no longer match the reference's
  grouping, and the new settings stay missing.
- **Restyle, regroup and add the settings that change daily use:** matches the screenshot and the reference's page
  order for the features Bunlet has, and adds six small settings.
- **Also adopt every 0.1.49 gap:** adds Focus and Do Not Disturb, custom island icons, custom sounds, more approval
  buttons and island widgets. Several need new permissions, new reply channels or new storage.

## Decision

Restyle, regroup and add the settings that change daily use.

**Look.** Follow [reference UI → Settings window](../notes/reference-ui.md#settings-window) with native SwiftUI
controls: a 190-point sidebar, SF Symbols line icons at 16 points, a gray selected item with a medium label, normal-case
section headers, 22-point semibold page titles, 13-point row titles, 11-point subtitles, 10-radius cards with inset
dividers, and a segmented control for two-way choices. Settings stays dark.

**Pages.** General, Agents, Notifications, Display, Pets and Icons, Sound; under "Advanced": Shortcuts, Statistics;
under "Bunlet": About.

- **General:** System (Launch at login). Expand (Open by: Hover or Click; Hover delay). Visibility (Always hide; Hide in
  fullscreen; Hide when no sessions; Auto-hide at idle). Terminal (the preferred terminal app). Remove all hook
  configuration. Quit Bunlet.
- **Agents:** unchanged.
- **Notifications:** Behavior (Expand when a session ends; Expand when action is needed; Reminder duration;
  Focus-aware suppression; Haptic feedback; Collapse when the pointer leaves). Sessions (Clear quiet sessions after).
- **Display:** Island Location (display preference, Show Notch). Panel Size (Maximum panel height; Maximum panel width;
  Reset). Notch Size (Notch width). Top Info Items (unchanged).
- **Pets and Icons:** pet size, pet mode and pet customization, moved from Display.
- **Sound, Shortcuts, Statistics, About:** restyled, with the same settings.

**New settings.**

- **Open by Hover or Click** replaces the Open on hover switch. Hover is the default. The saved switch carries over: on
  becomes Hover, off becomes Click.
- **Hover delay** from 0 to 1.0 seconds in 0.1-second steps, default 0.2 seconds (today's fixed 200 ms). It shows only
  with Hover.
- **Always hide** keeps the island hidden until the pointer rests on its spot, which reveals it. Shortcuts and the
  menu bar still open it.
- **Auto-hide at idle**, default off, hides the closed island after 1 minute with no session event and shows it again
  on the next event. Hovering its spot reveals it. It never hides an open island or one with a waiting request.
- **Maximum panel width** from 500 to 800 points, default 724 (today's width). Below about 700 the quota badges drop
  their countdowns, as they did before 724. Maximum panel height keeps Bunlet's 200 to 700 range. Reset restores both.
- **Notch width** adds 0 to 30 points to the closed pill, default 0.
- **Quit Bunlet** quits the app, as the menu bar's Quit does.

## Not built

Language (English only, as in 0021). Following macOS Focus or Do Not Disturb, which needs the Communication
Notifications permission. Lark meetings. Custom island state icons. A custom sound folder (Bunlet keeps system
sounds). A show or hide pet shortcut. Auto-accept edits, the plan card, and Keep asking through Terminal or iTerm
automation, which would need new reply channels. Switching the quota badge by clicking it (the Display setting covers
it). Per-agent approval modes beyond Codex's **Approve in**. Island Home widgets. Extensions, model services, skills,
data collection, Remote SSH and account features. Each can return in a later decision.

## Consequences

The saved last page keeps working: every existing page keeps its raw value, and the two new pages get their own. One
preference is migrated, from the hover switch to the open mode. Panel width becomes a setting that the island geometry
and window size read, so the fixed 760-point window grows with it. Hide in fullscreen, Always hide and Auto-hide at
idle share one rule for revealing the island on hover. [Settings](../specs/settings/settings.md) and
[session island](../specs/notch/session-island.md) describe the result.
