# Status

## Now

The activity bar, floating session monitor and animated White Holland Lop need an on-screen check.
OpenCode still needs a test with a real installation.

## Next

Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/run.sh`.

1. Check [island](specs/notch/session-island.md#open-work) opening, closing, row selection and hover.
   Check approval cards, custom activity layouts and quota pace markers. Confirm that an alert closes only an island it opened.
2. Drag the [pet](specs/pets/pet.md) out of the island. Check the dock highlight on return.
   Preview all seven poses in Settings. Check Settings in Light and Dark appearances.
3. Check the [connection warnings](specs/sessions/integration-health.md) and [hook launchers](specs/sessions/codex-setup.md#open-work).
   Connect [Antigravity](specs/sessions/antigravity-setup.md) with `/Applications/Antigravity.app`.
   Send a prompt, return to the session and remove the connection.
4. Install and connect [OpenCode](specs/sessions/opencode-setup.md#open-work).
   Send a prompt and check tool rows, Stop, return navigation and Remove.
5. Review the [Telegram proposal for locked screens](ROADMAP.md#replies-while-locked).

See the [roadmap](ROADMAP.md) for proposed features and the [spec index](specs/README.md) for current behavior.

## Blockers

None.
