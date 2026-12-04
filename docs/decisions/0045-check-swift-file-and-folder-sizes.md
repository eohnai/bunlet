# 0045: Check Swift file and folder sizes

- Status: accepted
- Date: 2026-12-04

## Context

A review of the files around 250 lines found several natural splits and some cohesive files. A warning gives a
reviewer room to keep related code together. A hard file limit bounds further growth. Folder counts help identify
places that are getting difficult to navigate, even when a single feature is still the best grouping.

## Decision

Check tracked Swift source and test files under `Sources/` and `Tests/` using the same Python command locally and
in CI. Count physical lines, including blank lines, comments and a final line without a newline.

| Measure | Warning | Error |
| --- | --- | --- |
| Lines in one Swift file | 251–300 | 301 or more |
| Tracked Swift files directly in one folder | 11 or more | None |

Evaluate each subfolder independently. The thirteen files already above 300 lines have temporary, path-specific
[ceilings](../../scripts/swift-size-exceptions.json). A file at its ceiling warns. Growth fails the check. When a
file shrinks, lower its ceiling to the measured length in the same change. Remove its entry at 300 lines or fewer
or when the file is deleted. A move carries its ceiling to the new path.

## Reasoning

The ceilings let every new file follow the limit immediately while existing code is split by responsibility.
A single dependency-free check covers both measurements. The separate formatting and SwiftLint adoption decision
continues to govern other rules. [0015](0015-adopt-swift-format-and-selected-swiftlint-rules.md)
