---
summary: GitHub Actions checks pull requests targeting main and pushes to main. The Required job combines the results.
---

# Continuous integration

## Behavior

`.github/workflows/ci.yml` checks pull requests targeting `main`, including drafts, and pushes to `main`.
A new push cancels the previous run for the same PR or for `main`. Manual runs are independent and always run
the full suite. Release runs have their own concurrency group.

Workflow, Contract and Required run on Linux. Workflow selects the scope for Tests and Build.

- **Full** runs both macOS jobs. This is the default for code changes, including draft PR updates.
- **Docs** skips both for changes confined to Markdown at the repository root or under `docs/`. PRs compare
  the base with the proposed merge. Pushes compare the previous and new tip and require a successful CI run on
  the previous tip so cancelling a code push cannot leave it untested. JSON fixtures still run Swift tests.
- **Verified** skips both after a merge to `main` when the latest CI run for the merged PR head succeeded
  and its unexpired build artifact name matches the pushed Git tree, run ID and attempt. The tree records the
  actual PR merge checkout. Workflow reads artifact metadata only. A mismatch, missing history or failed lookup
  falls back to full CI.

| Job | Runner | Limit | Work |
| --- | --- | --- | --- |
| Workflow | ubuntu-24.04 | 5 min | Selects scope, tests CI rules, checks Swift sizes and validates workflows with pinned actionlint |
| Tests | macos-26, Xcode 26.5 | 20 min | Runs the full Swift suite serially and exports test results and production coverage |
| Build | macos-26, Xcode 26.5 | 15 min | Packages, verifies, extracts and uploads the archive, then tests its helper with fictional input. Lints Swift code first |
| Contract | ubuntu-24.04 | 5 min | Runs `scripts/check-event-contract.py` |
| Required | ubuntu-24.04 | 2 min | Checks each result and evidence receipt against the selected scope |

The scripts in `scripts/ci/` record tool versions, run checks with bounded logs, build and verify the archive, export
coverage, read test results and compute the Required result. Build archives are kept for one day and reports for three.
`.github/workflows/release.yml` packages releases ([software updates](../settings/software-updates.md)).

## Requirements

- Run `python3 scripts/check-swift-size.py` on tracked Swift files in `Sources/` and `Tests/`. A file with 251–300
  lines warns. A file above 300 fails unless it matches its temporary ceiling. A folder with 11 or more direct
  Swift files warns. The Workflow job runs the same command and annotates findings. [Size policy](#decisions)
- Compiler warnings fail Tests and Build. `scripts/ci/swift_checks.py` holds the commands for CI and
  `python3 scripts/check.py`, which runs the code checks on a Mac before a pull request. [Decision](#decisions)
- `python3 scripts/lint.py` runs one pinned SwiftLint with the rules in `.swiftlint.yml`. The first run downloads it,
  checks its SHA-256 and keeps it outside the repository. The run fails if SwiftLint skips a rule.
  `scripts/tests/test_lint.py` proves that each rule fails on a bad example. [Decision](#decisions)
- Required accepts skipped Tests and Build only for Docs or Verified. It fails on missing or invalid scope,
  unexpected skips, failures, cancellations, missing results and malformed results.
- A GitHub ruleset on `main` blocks a merge or a push until Required passes, for administrators too. [Decision](#decisions)
- No retries, test exclusions, `continue-on-error` or ignored exit codes hide a failure. Missing reports fail the run.
- Build verifies identity and checksums before running the extracted helper. Its reports must include verification
  and helper results. The verifier checks pet artwork in flat and nested SwiftPM resource bundles.
- Workflows use `pull_request`, read-only permissions and checkout without stored credentials. Remote actions and tools
  are pinned to verified versions. Pull request runs need no release secrets.
- Runs use fictional input only and never read installed agents, credentials or real sessions.
- If the pinned Xcode disappears from the runner image, the run fails rather than silently using another version.

## Out of scope

- Signing, notarization and publishing, apart from the release workflow.

## Open work

- [ ] Add toolchain swift-format checks.
- [ ] Split the files in the [size exception list](../../../scripts/swift-size-exceptions.json) by responsibility, lowering
  or removing each ceiling as its file shrinks.
- [ ] Enforce coverage thresholds.
- [ ] Exercise Intel and multiple supported toolchain versions in the build matrix.
- [ ] Run sanitizer checks and repeated tests.
- [ ] Add secret and dependency scanning.
- [ ] Check app startup in CI.

- The Settings page renders hold the main actor for 10 to 15 seconds on a CI machine. A test that waits for main-actor
  work needs a limit well above that, such as 60 seconds. It returns as soon as the work is done.

## Decisions

- **Block changes to `main` until Required passes.** A failed check is no use if it can be ignored. Nobody bypasses the
  rule, so a GitHub Actions outage means waiting or editing the ruleset. A branch need not be up to date with `main`
  first, because rerunning CI after each merge costs more than it catches here. (2027-01-01)
- **Turn on only lint rules that catch real mistakes.** Each rule comes from a past bug or a rule in the
  [Swift guide](../../SWIFT-PRACTICES.md) that nothing checked. SwiftLint's default set is mostly style, and its extra
  errors would hide the important ones. Lint runs in Build because the custom rules need Xcode's SourceKit.
  Formatting stays open. This starts [0015](#decisions). (2027-01-01)
- **Leave two repeated mistakes without a new check.** Code that only some Swift versions compile is caught by the pinned
  Xcode, which also builds releases. Late results after a cancel were fixed twice, each with tests. One shared type would
  rewrite six working files, so wait for a third case. (2027-01-01)
- **Fail on compiler warnings in CI and `scripts/check.py`.** A warning that passes is easy to miss, and agents copy the
  code that caused it. Everyday builds still allow warnings so unfinished code can run. A new Xcode can add warnings,
  so fix them in the change that updates the pinned version. (2026-12-31)
- **Keep draft feedback and avoid duplicate macOS work.** Run native checks on draft code pushes to catch
  regressions early. Cancel superseded pushes and reuse a successful PR result only for the same tested tree.
  Markdown still gets Linux checks and a Required result. (2026-12-17)
- **Run helper checks in Build.** This revises [0014](#decisions) to avoid a second runner and archive download.
  Keep separate helper evidence and exercise the verified archive. Local Xcode 27.1 places pet resources under
  `Contents/Resources`, so validation accepts that layout alongside the flat one. (2026-12-17)

- **Run Swift tests serially in CI.** The Tests job uses `swift test --no-parallel` so slow Settings renders and
  process launches in other tests are less likely to delay quota reads and question replies past their deadlines.
  This costs some test time and keeps production timeouts and assertions intact. (2026-12-17)
- **0014. Use separate GitHub Actions jobs and one strict Required result.** The user chose comprehensive CI for this
  learning project. A minimal build-and-test job would leave out coverage, compatibility, reusable artifacts,
  cancellation and native checks. [Revised for Build and helper checks](#decisions) on 2026-12-17. (2026-10-31)
- **0015. Adopt toolchain swift-format and a pinned SwiftLint with selected rules.** The user approved automated
  formatting and linting as part of comprehensive CI. The existing guide had left code style to contributors and
  review. (2026-10-31)
- **0045. Warn at 251–300 lines, fail above 300 and warn above 10 direct Swift files.** One Python check covers both
  limits. Existing oversize files have ceilings that can only fall. A folder warning flags a review and leaves grouping
  to the feature. (2026-12-04)
