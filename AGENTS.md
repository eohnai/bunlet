# Project instructions

- Read `docs/STATUS.md` before working on this project.
- Find the relevant spec in `docs/specs/README.md` before changing code. Read the rationale in that spec and any decisions it links to.
- Update the owning spec when documented behavior changes. Update `docs/ARCHITECTURE.md` when module ownership or dependencies change.
- Keep current work and blockers in `docs/STATUS.md`. Update `docs/ROADMAP.md` when priorities change. Keep plans and test logs in commits or pull requests.
- Read `docs/SWIFT-PRACTICES.md` before writing or reviewing Swift code.
- Record choices and their rationale in the owning feature spec's Decisions section. Link there from related specs and distinguish open proposals from accepted decisions.
- VoiceOver/screen-reader testing is excluded from all feature acceptance at the user's request. Keep native labels, keyboard controls, Reduce Motion and focus behavior.
- Describe Bunlet directly. Keep layout, triggers, states, actions and limits in the owning spec.
- Bunlet is a native macOS app. The `NotchPet` name that remains in targets, helpers and saved-data folders is deliberate. See **Names** in `docs/ARCHITECTURE.md` before renaming anything.
- Do not start implementation until the user approves the task list.
- Never commit, push, or open a pull request without the user's explicit instruction.
- Preserve existing Codex, Claude Code, and Otty configuration when changing agent setup.
- Do not read or print credentials when inspecting notification or usage integrations.
- Keep runtime files, imported pet packs, and captured session data outside the repository.

## Code rules and what enforces them

Run `python3 scripts/check.py` before a pull request. CI runs the same checks.

| Rule | Enforced by |
| --- | --- |
| Leave no compiler warnings | `scripts/ci/swift_checks.py` |
| Keep Swift files to 300 lines | `scripts/check-swift-size.py` |
| Name the thread for each notification listener | Lint: `listener_names_its_thread` |
| Observe stores through `ObservationLoop` | Lint: `observation_loop` |
| Use Swift Testing, not XCTest | Lint: `swift_testing` |
| Give list items an identity from the data | Lint: `stable_list_identity` |
| Call a method in a closure when it sets a `Binding` | Lint: `binding_setter_closure` |
| Load packaged files through `AppResourceDirectory` | Lint: `packaged_resources` |
| Keep `@State` private | Lint: `private_swiftui_state` |
| No force unwraps outside tests | Lint: `force_unwrapping` |
| No `try!` or `as!` | Lint: `force_try`, `force_cast` |

When the user corrects a repeated mistake, add a check for it and a row here. If a type or a design can prevent it, prefer that.
Add a good and a bad example of each lint rule to `scripts/tests/test_lint.py`.
For an exception, put `// swiftlint:disable:next <rule> - <reason>` above the line and ask the user to approve it.

## Documentation

Keep one spec per feature. Start with a short summary. Describe current behavior and list remaining tasks under **Open work**.
A fix that restores documented behavior needs no rewrite. Check the code when it disagrees with a spec.
Date each decision. When a decision changes, link to its replacement. Mark unresolved choices as open.

- **0011. Keep one spec per feature, grouped by area.** The [index](docs/specs/README.md) lists each feature once.
  This keeps the feature list in one place. (2026-10-29, revised 2026-12-15)
- **0033. Keep docs current.** Record each decision in the spec that explains it.
  Update other guides only when their subject changes. Repeating release details across guides caused merge conflicts.
  Git retains earlier designs. (2026-11-25, revised 2026-12-03 and 2026-12-15)
