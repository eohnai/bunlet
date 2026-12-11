---
summary: Settings → About → Check for Updates installs signed releases through Sparkle, and a GitHub workflow packages them.
---

# Software updates

## How it works

Bunlet uses Sparkle for manual updates ([0028](#decisions)). **Settings →
About → Check for Updates** reads the appcast at
`https://github.com/eohnai/bunlet-releases/releases/latest/download/appcast.xml`. Sparkle shows the release, downloads it,
checks its Ed25519 signature, asks to install and relaunches. Development builds have no feed and say so.

The bundle identifier stays the same across releases. Preferences live outside the bundle, and the hooks run
launchers outside it ([0043](../sessions/codex-setup.md#decisions)), so an update keeps both working, even if the app moves.

## Release a version

1. Open **Actions → Package Bunlet release → Run workflow** on `main` and enter a version without the `v`, such as
   `0.1.5`. Pushing a tag such as `v0.1.5` also works.
2. The workflow tests and builds that commit on Apple silicon with Sparkle enabled, signs the ZIP and the appcast with
   the `BUNLET_SPARKLE_SIGNING_KEY` secret, checks the signature against the key built into Bunlet, uploads the draft
   release to the public `eohnai/bunlet-releases` repository using the `BUNLET_RELEASES_TOKEN` secret (a fine-grained
   PAT with `Contents: Read and write` scoped to `eohnai/bunlet-releases`), and tags the source commit in
   `eohnai/bunlet` only after those steps pass. It refuses a version that is not `X.Y.Z` or a tag that already names
   another commit. The build number is the workflow run number plus two.
3. Review the draft release and its two assets in `eohnai/bunlet-releases`, then publish it as **Latest**. Only then
   does Check for Updates offer it.

To package locally, build with `BUNLET_ENABLE_SPARKLE=1 BUNLET_BUILD_CONFIGURATION=release bash scripts/run.sh
--build-only`, then run `scripts/package-update.py` with the Sparkle tools. Keep the private key in the Keychain or a
protected file outside the repository.

## Requirements

- Publish the ZIP and the appcast together. Mark a release Latest only when it has both.
- Release builds have an ad-hoc code signature and are not notarized.

## Delivered

- [x] Package signed Sparkle releases and offer manual updates from Settings → About.

## Open work

- [ ] Verify **Check for Updates** in a release build after publishing to `eohnai/bunlet-releases` (builds up to 0.3.0
  pointed at the private source repository and need one manual install onto a release using the new feed URL).

## Known limitation

- Version 0.1.2 crashes at launch, so its users must download a newer release by hand.

## Decisions

- **0028. Use Sparkle for signed in-app updates from About.** The user chose to verify an ad-hoc-signed update before
  notarizing releases. Keep the updater out of ordinary developer builds. (2026-11-24)
- **Host signed releases and the Sparkle appcast in a separate public repository (`eohnai/bunlet-releases`) instead of
  making `eohnai/bunlet` public.** Sparkle fetches the appcast unauthenticated, so GitHub returns 404 while the source
  repository is private; a dedicated public releases repository keeps the source private while serving updates over
  GitHub Releases. (2026-12-11)
