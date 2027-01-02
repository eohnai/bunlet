# Keep Awake

Start a build, keep the Mac awake for 45 minutes and let the display turn off.
The run continues when the island closes.

[Island navigation](island-pages.md#decisions) keeps the run available across page changes.

## Controls

Use the fourth page. Put the current state beside a native Keep Awake switch.
Start off on launch. Show "Normal sleep settings" when idle.
Turning the switch on starts a one-hour run. Turning it off stops any run.

| Choice | Result |
| --- | --- |
| 15 min, 30 min, 1 h, 2 h, 4 h, 8 h | Start immediately. Click the selected preset again to stop. |
| For… | Enter 1 to 525,600 whole minutes and choose Start. |
| Until… | Choose a local date and time within the next 365 days. Confirm with Start. |
| Until stopped | Keep the Mac awake until Stop or quit. Show "Ends when you stop it or quit Bunlet." |

Put the six presets and two end choices in two rows of four. Place For… next to the switch.
Show a checkmark on the active choice. Put "Keep display on" below the choices, off by default.
Explain that keeping the display on uses more battery. Changing this option keeps the original deadline.

Show the end time and remaining minutes during a timed run. Show "Less than a minute" for the final minute.
Show Stop beside the status. While active, show a timer button in the expanded header. It opens Keep Awake in one click.
Offer Stop in the menu bar even when the island is hidden. Hide the timer button while answering. Keep menu Stop available.

## Timing and failures

- Reject blank, fractional, zero or negative minutes and past end times. Explain how to correct the value inline.
  Cancel or Escape discards the edit. Keep any current run until the replacement succeeds.
- Use elapsed time including sleep for durations. Resolve Until to one instant at confirmation.
  Changing time zones changes its displayed time only. Check deadlines on wake and clock changes.
- Keep one active run. Ignore callbacks for a replaced run. On expiry, Stop or quit, release all requests Bunlet owns.
  Pressing Stop twice has the same effect as pressing it once. Never resume a run after relaunch.
- If starting fails, show "Couldn't keep the Mac awake. Try again."
  Keep the switch consistent with the actual request.
  If the display request fails, keep the system request and explain that the display can sleep.
  If cleanup fails, keep a visible warning and Retry until release is confirmed.

## Limits

[Idle sleep prevention](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridlesystemsleep)
allows display sleep, explicit Sleep, lid-close sleep and low-battery sleep.
The optional [display request](https://developer.apple.com/documentation/iokit/kiopmassertiontypepreventuseridledisplaysleep) prevents idle display sleep.
Leave locking, security settings and other apps' requests alone. Never simulate input.

## Decisions

- **Fourth page with a timer button during a run.** The page fits the duration choices. The button avoids three swipes to stop a run. (2026-12-23)
- **Share one controller for timed and indefinite native power requests.**
  A separate `caffeinate` process would need its own exit handling. Give macOS a [timeout](https://developer.apple.com/documentation/iokit/1557078-iopmassertioncreatewithdescripti)
  for each timed request. Use no timeout for Until stopped. Reconcile automatic expiry before releasing a request again. (2026-12-26)
- **Open:** Can Bunlet support closed lids without leaving sleep disabled after a crash?
  [Vorssaint](https://github.com/vorssaint/vorssaint-utils/blob/21781eed37f3344795974cf7c8a3cfc9eccc7e5a/Sources/Vorssaint/Services/KeepAwakeManager.swift#L866-L1000)
  changes a privileged system setting. Keep this [investigation](../../ARCHITECTURE.md#open-spikes) separate. Omit the switch for now. (2026-12-23)

- **Default to one hour.** This prevents an accidental indefinite run. The display preference lasts until quit. (2026-12-26)
- **Bound custom times to 365 days.** Both editors use one limit to keep timer calculations bounded.
  Choose Until stopped for longer runs. (2026-12-26)
- **Use separate clocks.** A continuous clock measures durations across sleep. A fixed date anchors Until.
  Recheck on wake and clock changes. Refresh the native timeout when the clock changes during Until. (2026-12-26)

## Done when

On a Mac, start a one-minute run. Check Bunlet's entry in `pmset -g assertions` before and after expiry.
Repeat with the display option. Start Until stopped, close the panel and stop from the menu.
Quit during a run. Check that Bunlet leaves no requests and relaunches idle.

## Open work

### Implementation

- [ ] Investigate closed-lid behavior separately and record whether to propose a follow-up.

### Verification

- [ ] Check repeated preset clicks, keyboard editing, Cancel and Escape during an active run.
- [ ] Check the timer button, menu Stop with the island hidden and quit during a run.
- [ ] Check wake after expiry and a time zone change on a Mac.
