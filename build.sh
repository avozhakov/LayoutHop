#!/bin/bash
set -euo pipefail

project=$(cd "$(dirname "$0")" && pwd)
product=LayoutHop
# Spotlight skips folders named *.noindex. When it indexes a built copy, macOS registers that copy too,
# and System Settings → Menu Bar can then attach LayoutHop to the wrong copy and hide its icon.
output="$project/build.noindex"
mkdir -p "$output"
stage=$(mktemp -d "$output/.stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT

app="$stage/$product.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$project/Info.plist" "$app/Contents/Info.plist"

sdk=$(xcrun --sdk macosx --show-sdk-path)
xcrun swift -sdk "$sdk" -module-cache-path "$stage/ModuleCache" \
    "$project/Artwork/render-icon.swift" "$app/Contents/Resources/$product.icns" "$stage/$product-icon.png"

for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -O -target "$arch-apple-macosx13.0" -sdk "$sdk" \
        -module-cache-path "$stage/ModuleCache" \
        "$project"/Sources/*.swift -o "$stage/$product-$arch"
done
xcrun lipo -create "$stage/$product-arm64" "$stage/$product-x86_64" \
    -output "$app/Contents/MacOS/$product"
# An ad-hoc signature changes with every build, so macOS forgets the granted permissions.
# Set SIGN_IDENTITY to a code signing certificate name to keep them across rebuilds.
/usr/bin/codesign --force --sign "${SIGN_IDENTITY:--}" --timestamp=none "$app"

rm -rf "$output/$product.app"
mv "$app" "$output/$product.app"
mv "$stage/$product-icon.png" "$output/$product-icon.png"
printf '%s\n' "$output/$product.app"
