---
summary: Settings → About → Check for Updates installs signed releases through Sparkle, and a GitHub workflow packages them.
---

# Software updates

Status: done

## Behavior

Bunlet uses Sparkle for manual updates ([0028](#decisions)). **Settings →
About → Check for Updates** reads the appcast at
`https://github.com/eohnai/bunlet/releases/latest/download/appcast.xml`. Sparkle shows the release, downloads it,
checks its Ed25519 signature, asks to install and relaunches. Development builds have no feed and say so.

The bundle identifier stays the same across releases. Preferences live outside the bundle, and the hooks run
launchers outside it ([0043](../sessions/codex-setup.md#decisions)), so an update keeps both working, even if the app moves.

## Release a version

1. Open **Actions → Package Bunlet release → Run workflow** on `main` and enter a version without the `v`, such as
   `0.1.5`. Pushing a tag such as `v0.1.5` also works.
2. The workflow tests and builds that commit on Apple silicon with Sparkle enabled, signs the ZIP and the appcast with
   the `BUNLET_SPARKLE_SIGNING_KEY` secret, checks the signature against the key built into Bunlet, and uploads a draft release to
   `eohnai/bunlet` with the built-in GitHub Actions token. It tags the source commit after the upload succeeds.
   It refuses a version that is not `X.Y.Z` or a tag that already names
   another commit. The build number is the workflow run number plus two.
3. Review the draft release and its two assets in `eohnai/bunlet`, then publish it as **Latest**. Only then
   does Check for Updates offer it.

To package locally, build with `BUNLET_ENABLE_SPARKLE=1 BUNLET_BUILD_CONFIGURATION=release bash scripts/run.sh
--build-only`, then run `scripts/package-update.py` with the Sparkle tools. Keep the private key in the Keychain or a
protected file outside the repository.

## Requirements

- Publish the ZIP and the appcast together. Mark a release Latest only when it has both.
- Release builds have an ad-hoc code signature and are not notarized.

## Open work

- [x] Verify **Check for Updates** after publishing the first new release in `eohnai/bunlet`.

## Results

Checked on 2027-01-01 with the published 0.5.1 release, built from `848fab4`.

- **Check for Updates** installed 0.5.1 and Bunlet relaunched. The user confirmed this on their Mac.
- Sparkle's install folder changed at 17:40:58, the same second the new version started.

## Known limitation

- Builds that use the deleted `eohnai/bunlet-releases` feed need one manual install from
  [Bunlet releases](https://github.com/eohnai/bunlet/releases/latest). Builds through 0.3.0 already use the restored feed.
- Version 0.1.2 crashes at launch, so its users must download a newer release by hand.

## Decisions

- **0028. Use Sparkle for signed in-app updates from About.** The user chose to verify an ad-hoc-signed update before
  notarizing releases. Keep the updater out of ordinary developer builds. (2026-11-24)
- **Host signed releases and the Sparkle appcast in a separate public repository (`eohnai/bunlet-releases`) instead of
  making `eohnai/bunlet` public.** Sparkle fetches the appcast unauthenticated, so GitHub returns 404 while the source
  repository is private; a dedicated public releases repository keeps the source private while serving updates over
  GitHub Releases. (2026-12-11, replaced by [the public source repository decision](#public-source))
- <a id="public-source"></a>**Publish releases in `eohnai/bunlet`.** The source repository is now public.
  Sparkle can read its feed without signing in. The workflow can use its built-in token for both releases and tags.
  (2026-12-21)
