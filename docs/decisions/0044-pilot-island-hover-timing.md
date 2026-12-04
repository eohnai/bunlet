# 0044: Organize app files by feature and pilot a state machine for island hover timing

- Status: accepted
- Date: 2026-12-04
- Amends the presentation guidance in [0002](0002-use-mvvm-with-services.md).

## Context

Hover-open and leave-to-close share a timer in `NotchPanelController`. A pointer can leave and return while a timer
callback is queued. Sleep, settings changes and a press to drag the pill can also invalidate a scheduled action.
Tests for individual visibility and dismissal rules do not exercise that ordering.

## Decision

Group related app files in feature folders within the existing Swift targets. Keep file moves separate from changes
in behavior. Pilot a plain Swift state machine for hover-open and leave-to-close. Given its current state and an
event, it decides which timer to schedule or cancel and whether the panel should open or close. Each scheduled timer
has an identity so a late callback from an earlier pointer visit can be ignored.

One AppKit controller owns the panel, focus, monitors, timer tasks and teardown. Expansion has one stored value.
Pointer entry still cancels notification auto-close. Closing after an outside click leaves focus with the clicked app.
Shared stores continue to own domain state, and screens with their own workflow can use a presentation model.
[D3](../DECISIONS.md#d3-add-view-models-only-where-a-view-owns-state) still applies.

## Reasoning and scope

Keeping all timing in the controller makes sequence tests depend on a window and elapsed time. A pure transition can
be tested by delivering a timer event explicitly. AppKit still needs an on-screen check for focus and pointer behavior.
This decision covers the hover pilot. Extending the pattern to reveal, idle hiding or notification-driven opening
depends on the pilot results.
