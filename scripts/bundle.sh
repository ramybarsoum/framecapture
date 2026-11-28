#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build
bin="$(swift build --show-bin-path)"
app=".build/FrameCapture.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
iconset="$scratch/FrameCapture.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" assets/FrameCapture.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" assets/FrameCapture.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns "$iconset" --output "$app/Contents/Resources/FrameCapture.icns"
rm -f "$app/Contents/Resources/CaptureMascot.png"
mkdir -p "$app/Contents/Resources/Fonts"
cp assets/fonts/*.ttf assets/fonts/*-OFL.txt "$app/Contents/Resources/Fonts/"
install -m 755 "$bin/FrameCapture" "$app/Contents/MacOS/FrameCapture"
cp scripts/Info.plist "$app/Contents/Info.plist"
sparkle=".build/artifacts/sparkle/Sparkle"
framework="$sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
test -d "$framework"
cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
mkdir -p "$app/Contents/Frameworks"
rm -rf "$app/Contents/Frameworks/Sparkle.framework"
ditto "$framework" "$app/Contents/Frameworks/Sparkle.framework"
./scripts/sign-bundle.sh "$app"
printf '%s\n' "$PWD/$app"
