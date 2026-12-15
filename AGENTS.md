# Project instructions

- Read `docs/STATUS.md` before working on this project.
- Find the relevant spec in `docs/specs/README.md` before changing code. Read the rationale in that spec and any decisions it links to.
- Update the owning spec when documented behavior changes. Update `docs/ARCHITECTURE.md` when module ownership or dependencies change.
- Keep current work and blockers in `docs/STATUS.md`. Update `docs/ROADMAP.md` when priorities change. Keep plans and test logs in commits or pull requests.
- Read `docs/SWIFT-PRACTICES.md` before writing or reviewing Swift code.
- Record choices and their rationale in the owning feature spec's Decisions section. Link there from related specs and distinguish open proposals from accepted decisions.
- VoiceOver/screen-reader testing is excluded from all feature acceptance at the user's request. Keep native labels, keyboard controls, Reduce Motion and focus behavior.
- Document external UI references in `docs/notes/reference-adoption.md` and `docs/notes/reference-ui.md`. Describe layout, triggers, states, actions and limits so readers can implement the behavior without the app or chat.
- Bunlet is a native macOS app. The `NotchPet` name that remains in targets, helpers and saved-data folders is deliberate. See **Names** in `docs/ARCHITECTURE.md` before renaming anything.
- Do not start implementation until the user approves the task list.
- Never commit, push, or open a pull request without the user's explicit instruction.
- Preserve existing Codex, Claude Code, and Otty configuration when changing agent setup.
- Do not read or print credentials when inspecting notification or usage integrations.
- Keep runtime files, imported pet packs, and captured session data outside the repository.

