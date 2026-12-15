---
summary: Every pull request and push to main builds, tests and checks Bunlet on GitHub Actions, with one strict Required result.
---

# Continuous integration

## How it works

`.github/workflows/ci.yml` runs on pull requests to `main`, pushes to `main` and manual runs, with no path filters, so a
documentation-only change also gets a result. A newer run cancels an older one for the same pull request. Runs on
`main` always finish.

| Job | Runner | Limit | Work |
| --- | --- | --- | --- |
| Workflow | ubuntu-24.04 | 5 min | Tests and runs the Swift size check, then validates workflow syntax with a pinned actionlint |
| Tests | macos-26, Xcode 26.5 | 20 min | Runs the full Swift suite, exports test results and production coverage |
| Build | macos-26, Xcode 26.5 | 15 min | Packages the app and helpers, checks the bundle, uploads one archive and manifest |
| Helper | macos-26, Xcode 26.5 | 10 min | Downloads that archive, checks its identity and checksums, runs fictional helper process checks |
| Contract | ubuntu-24.04 | 5 min | Runs `scripts/check-event-contract.py` |
| Required | ubuntu-24.04 | 2 min | Passes only if every job above succeeded |

The scripts in `scripts/ci/` record tool versions, run checks with bounded logs, build and verify the archive, export
coverage, read test results and compute the Required result. Build archives are kept for one day and reports for three.
`.github/workflows/release.yml` packages releases ([software updates](../settings/software-updates.md)).

## Requirements

- Run `python3 scripts/check-swift-size.py` on tracked Swift files in `Sources/` and `Tests/`. A file with 251–300
  lines warns. A file above 300 fails unless it matches its temporary ceiling. A folder with 11 or more direct
  Swift files warns. The Workflow job runs the same command and annotates findings. [Size policy](#decisions)
- Required fails on any failed, cancelled, skipped, missing or malformed job result.
- No retries, test exclusions, `continue-on-error` or ignored exit codes hide a failure. Missing reports fail the run.
- The Helper job uses Build's exact archive and never rebuilds. A missing or altered archive fails before anything runs.
- Workflows use `pull_request`, read-only permissions and checkout without stored credentials. Remote actions and tools
  are pinned to verified versions. Pull request runs need no release secrets.
- Runs use fictional input only and never read installed agents, credentials or real sessions.
- If the pinned Xcode disappears from the runner image, the run fails rather than silently using another version.

## Out of scope

- Signing, notarization and publishing, apart from the release workflow.
- Branch protection and merge rules in repository settings.

## Delivered

- [x] Check Swift file lengths and direct folder counts with the local size command and wire it into the Workflow job.
- [x] Run workflow validation, Swift tests, packaging, helper and contract checks behind the Required job.
- [x] Stabilize `versionProbeBoundsItsProcessAndOutput(agent: .codex)` and `connectsAndRemovesHooksFromCleanDesktopConfiguration(agent: .claude)` in the parallel suite by setting `FD_CLOEXEC` on probe pipes, handling exited children whose pipe stays open, and avoiding `.utility` priority starvation.

## Open work

- [ ] Add formatting and selected SwiftLint checks.
- [ ] Split the files in the [size exception list](../../../scripts/swift-size-exceptions.json) by responsibility, lowering
  or removing each ceiling as its file shrinks.
- [ ] Enforce coverage thresholds.
- [ ] Exercise Intel and multiple supported toolchain versions in the build matrix.
- [ ] Run sanitizer checks and repeated tests.
- [ ] Add secret and dependency scanning.
- [ ] Check app startup in CI.
- [ ] Set up repository merge gates for the strict Required result.

- The Settings page renders hold the main actor for 10 to 15 seconds on a CI machine. A test that waits for main-actor
  work needs a limit well above that, such as 60 seconds. It returns as soon as the work is done.

## Decisions

- **0014. Use separate GitHub Actions jobs and one strict Required result.** The user chose comprehensive CI for this
  learning project. A minimal build-and-test job would leave out coverage, compatibility, reusable artifacts,
  cancellation and native checks. (2026-10-31)
- **0015. Adopt toolchain swift-format and a pinned SwiftLint with selected rules.** The user approved automated
  formatting and linting as part of comprehensive CI. The existing guide had left code style to contributors and
  review. (2026-10-31)
- **0045. Warn at 251–300 lines, fail above 300 and warn above 10 direct Swift files.** One Python check covers both
  limits. Existing oversize files have ceilings that can only fall. A folder warning flags a review and leaves grouping
  to the feature. (2026-12-04)
