---
summary: Session menus and Alerts & Sound control which events can interrupt work.
---

# Session alerts

The island lists pending requests and the latest turn results. Open **…** on a row for
[recent activity](session-cards.md). Silencing a session leaves its requests visible.

Right-click a session in the island or full desktop monitor to mute it or snooze alerts for 15, 30 or 60 minutes.
Use **Resume alerts now** or **Unmute session** to restore alerts early. Snoozing skips interruptions during the
chosen interval. It sends no reminder afterward.

## Settings → Alerts & Sound

- **Agent Alerts** controls which events can trigger a sound or open the panel for the selected agent.
  Session starts only play a sound. The [panel and sound settings](../settings/settings.md) apply to allowed events.
- **Follow macOS Focus** silences session sounds and automatic opening while Focus is active. It starts off.
  The build must have the Communication Notifications capability and macOS must grant Focus access.
  Unsupported builds show why the switch is unavailable.
- **Keep the panel closed in the active app** skips automatic opening when the session’s own app is in front.
  This switch leaves sounds unchanged.

Sleep and five minutes of keyboard, pointer or scroll inactivity also suppress interruptions.

## Open work

- [ ] Check a snoozed session and a second waiting session together. Verify Focus on a build with the required capability.

## Decisions

- Keep a single session list. Per-session activity gives context without maintaining a second history or unread count.
  Save agent rules and the Focus preference. Session mutes and snoozes expire when monitoring loses the session,
  when it ends or when Bunlet quits.
- Choose one interruption per observed update. A pending request takes priority over completions. A silenced
  request leaves other sessions eligible. Unchanged snapshots produce no alerts.
- Read Focus status with the public API after opt-in. Unknown status keeps alerts available because an unavailable
  reading does not establish that Focus is active.
