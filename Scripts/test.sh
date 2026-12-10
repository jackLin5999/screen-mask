#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
sources=()
for source in "$root"/Sources/*.swift; do
    if [[ "${source##*/}" != main.swift ]]; then
        sources+=("$source")
    fi
done

# Give the test runner a separate bundle identity and preference domain.
app="$stage/SubtitleMaskChecks.app"
mkdir -p "$app/Contents/MacOS"
cp "$root/Info.plist" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.subtitlemask.Checks "$app/Contents/Info.plist"
xcrun swiftc -module-cache-path "$stage/module-cache" "${sources[@]}" \
    "$root/Tests/Checks.swift" -o "$app/Contents/MacOS/SubtitleMask"
codesign --force --sign - "$app"
"$app/Contents/MacOS/SubtitleMask"
