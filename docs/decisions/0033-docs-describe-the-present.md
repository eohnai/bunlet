# 0033: Keep specs current

- Status: accepted
- Adopted: 2026-11-25. Revised: 2026-12-03.
- Amends [0011](0011-organize-records-by-feature.md).

The [spec index](../specs/README.md) lists features by area. Start each spec with a one-line summary. Describe how the
feature works, its requirements, and what remains open. When behavior changes, edit the spec in place. Check the code
when the two disagree.

Keep feature decisions beside the behavior they explain. Include the reason when it would help a contributor
understand a constraint or avoid reintroducing a problem. Put choices that apply across features in the
[architecture guide](../ARCHITECTURE.md) or [Swift practices](../SWIFT-PRACTICES.md). Label proposals and accepted
work that has yet to ship.

When folding an existing decision into a spec, update its references before removing the old record. Git keeps
superseded designs. Commit messages and pull requests hold plans, verification logs and run details.
