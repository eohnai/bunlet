#!/bin/bash
set -euo pipefail

if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--build-only" ) ]]; then
    echo "Usage: bash scripts/run.sh [--build-only]" >&2
    exit 2
fi

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dev_dir="${BUNLET_BUILD_DIRECTORY:-${TMPDIR:-/private/tmp}/notch-pet-dev}"
build_dir="$dev_dir/build"
app_dir="$dev_dir/Bunlet.app"
configuration="${BUNLET_BUILD_CONFIGURATION:-debug}"
strict_flags=()
# CI and scripts/check.py set this. Everyday builds allow warnings while work is unfinished.
if [[ "${BUNLET_WARNINGS_AS_ERRORS:-0}" == "1" ]]; then
    strict_flags=(-Xswiftc -warnings-as-errors)
fi

# Keep compiler output on stderr so stdout contains only the app bundle path.
# macOS ships Bash 3.2, which rejects a plain expansion of an empty array under set -u.
swift build --package-path "$project_dir" --scratch-path "$build_dir" --configuration "$configuration" \
    ${strict_flags[@]+"${strict_flags[@]}"} >&2
binary_dir="$(swift build --package-path "$project_dir" --scratch-path "$build_dir" --configuration "$configuration" --show-bin-path)"

mkdir -p "$app_dir/Contents/MacOS"
mkdir -p "$app_dir/Contents/Resources"
cp "$project_dir/Resources/Info.plist" "$app_dir/Contents/Info.plist"
cp "$project_dir/Resources/Bunlet.icns" "$app_dir/Contents/Resources/"
cp "$binary_dir/NotchPet" "$app_dir/Contents/MacOS/NotchPet"
cp "$binary_dir/NotchPetHook" "$app_dir/Contents/MacOS/NotchPetHook"
cp "$binary_dir/NotchPetStatusLine" "$app_dir/Contents/MacOS/NotchPetStatusLine"
cp "$binary_dir/NotchPetActionHook" "$app_dir/Contents/MacOS/NotchPetActionHook"
cp -R "$binary_dir/NotchPet_Pet.bundle" "$app_dir/Contents/Resources/"
cp -R "$binary_dir/NotchPet_NotchPet.bundle" "$app_dir/Contents/Resources/"
if [[ "${BUNLET_ENABLE_SPARKLE:-0}" == "1" ]]; then
    mkdir -p "$app_dir/Contents/Frameworks"
    /usr/bin/ditto "$binary_dir/Sparkle.framework" "$app_dir/Contents/Frameworks/Sparkle.framework"
fi
/usr/bin/plutil -lint "$app_dir/Contents/Info.plist" >&2

if [[ "${1:-}" == "--build-only" ]]; then
    printf '%s\n' "$app_dir"
else
    /usr/bin/open "$app_dir"
    printf 'Launched %s\n' "$app_dir"
fi
