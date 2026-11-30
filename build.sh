#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/PawShift.app"
CACHE="${TMPDIR:-/tmp}/pawshift-swift-cache"
mkdir -p "$CACHE"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pawshift-build.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
STAGED="$BUILD_DIR/PawShift.app"
mkdir -p "$STAGED/Contents/MacOS" "$STAGED/Contents/Resources"
for ARCH in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -O -target "$ARCH-apple-macosx14.0" -module-cache-path "$CACHE" \
    -framework Cocoa -framework SwiftUI -framework ApplicationServices \
    Sources/*.swift -o "$BUILD_DIR/PawShift-$ARCH"
done
lipo -create "$BUILD_DIR/PawShift-arm64" "$BUILD_DIR/PawShift-x86_64" -output "$STAGED/Contents/MacOS/PawShift"
cp -X Info.plist "$STAGED/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then cp -X Resources/AppIcon.icns "$STAGED/Contents/Resources/"; fi
# Build the seal before copying to a folder that Finder or a file provider may annotate.
codesign --force --sign - "$STAGED"
codesign --verify --strict --deep "$STAGED"
mkdir -p "$APP"
cp -RX "$STAGED/." "$APP/"
xattr -dr com.apple.FinderInfo "$APP" 2>/dev/null || true
xattr -dr com.apple.ResourceFork "$APP" 2>/dev/null || true
echo "Built: $APP"
