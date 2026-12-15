---
summary: Bunlet keeps feature behavior, decisions and open work in specs organized by area.
---

# Project records

Find the owning feature in the [spec index](../README.md). Each spec starts with a one-line summary and describes
current behavior, its requirements and open work. Check the code when it disagrees with the spec.

Record a dated choice and its reason in the owning spec's **Decisions** section. Link there from related specs.
Mark unresolved choices as **Open** and give each a task to settle it. When a decision changes, date the
replacement and mark the earlier choice as replaced. Distinguish proposals from accepted work that has yet to ship.

## What to update

| When this changes | Update |
| --- | --- |
| Documented behavior or a feature decision | The owning spec in the [index](../README.md) |
| Module ownership or dependencies | [Architecture](../../ARCHITECTURE.md) |
| Current work or blockers | [Status](../../STATUS.md) |
| Feature priorities | [Roadmap](../../ROADMAP.md) |
| Swift coding rules | [Swift practices](../../SWIFT-PRACTICES.md) |

A fix that restores documented behavior needs no rewrite. Keep plans and test results in commits or pull requests.

## Decisions

- **0011. Keep one spec per feature, grouped by area.** The [index](../README.md) lists each feature once.
  Separate area lists repeated the index and could fall behind it. (2026-10-29, revised 2026-12-15)
- **0033. Keep docs current.** Record each decision in the spec that explains it.
  Update other guides only when their subject changes. Repeating release details across guides caused merge conflicts.
  Git retains earlier designs. (2026-11-25, revised 2026-12-03 and 2026-12-15)
