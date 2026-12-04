---
summary: Bunlet keeps feature behavior, decisions and open work in specs organized by area.
---

# Project records

Find the owning feature in the [spec index](../README.md). Each spec starts with a one-line summary and describes
current behavior, its requirements and open work. Check the code when it disagrees with the spec.

Record a dated choice and its reason in the owning spec's **Decisions** section. Link there from related specs.
Mark unresolved choices as **Open** and give each a task to settle it. When a decision changes, date the
replacement and mark the earlier choice as replaced. Distinguish proposals from accepted work that has yet to ship.

The [architecture guide](../../ARCHITECTURE.md) maps ownership across features. [Swift practices](../../SWIFT-PRACTICES.md)
describes the rules for writing and reviewing code. When behavior changes, update the relevant spec, architecture and
status in place. Keep previous designs in Git and keep run details and verification logs in commits and pull requests.

## Decisions

- **0011. Keep one spec per feature, grouped by area.** The user chose feature specs over one project spec and wanted
  delivered features to stay discoverable. (2026-10-29)
- **0033. Keep specs current and record each decision with the feature that motivated it.** Git, commits and pull
  requests hold earlier designs and verification. Maintaining those histories in feature docs made it harder to find
  current behavior. Revised 2026-12-03. (2026-11-25)
