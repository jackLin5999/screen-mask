#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

app="$stage/Screen Mask.app"
output_app="$root/build/Screen Mask.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$root/Info.plist" "$app/Contents/Info.plist"
iconset="$stage/AppIcon.iconset"
icon_source="$root/Resources/AppIcon.png"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    retina_size=$((size * 2))
    sips -z "$size" "$size" "$icon_source" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$retina_size" "$retina_size" "$icon_source" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns --output "$app/Contents/Resources/AppIcon.icns" "$iconset"

sdk="$(xcrun --sdk macosx --show-sdk-path)"

for arch in arm64 x86_64; do
    xcrun swiftc -sdk "$sdk" -target "$arch-apple-macosx13.0" -O -whole-module-optimization \
        -module-cache-path "$stage/module-cache" -module-name SubtitleMask "$root"/Sources/*.swift -o "$stage/SubtitleMask-$arch"
done
xcrun lipo -create "$stage/SubtitleMask-arm64" "$stage/SubtitleMask-x86_64" \
    -output "$app/Contents/MacOS/SubtitleMask"
signing_identity="${SCREEN_MASK_SIGN_IDENTITY:-${SUBTITLE_MASK_SIGN_IDENTITY:-}}"
if [[ -z "$signing_identity" ]]; then
    signing_identity="$(security find-identity -p codesigning 2>/dev/null |
        awk '/"Subtitle Mask Local Signing"/ && !found { print $2; found=1 }' || true)"
    if [[ -n "$signing_identity" ]]; then
        # Keep the same designated requirement across builds signed by this certificate.
        printf 'designated => identifier "local.subtitlemask.SubtitleMask" and certificate leaf = H"%s"\n' \
            "$signing_identity" > "$stage/signing-requirement.txt"
        codesign --force --sign "$signing_identity" --requirements "$stage/signing-requirement.txt" "$app"
    else
        for existing_app in "$output_app" "$root/build/Subtitle Mask.app"; do
            if [[ -d "$existing_app" ]] &&
                codesign -d -r- "$existing_app" 2>&1 | grep -q '^designated =>'; then
                printf '%s\n' 'Existing build uses a signing identity. Run with that identity available to preserve macOS permissions.' >&2
                exit 1
            fi
        done
        codesign --force --sign - "$app"
    fi
else
    codesign --force --sign "$signing_identity" "$app"
fi
codesign --verify --strict "$app"

mkdir -p "$root/build"
ditto "$app" "$output_app"
printf '%s\n' "$output_app"
