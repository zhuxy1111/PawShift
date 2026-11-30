#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/PawShift.app"
CACHE="${TMPDIR:-/tmp}/pawshift-swift-cache"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$CACHE"
BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pawshift-build.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
for ARCH in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -O -target "$ARCH-apple-macosx14.0" -module-cache-path "$CACHE" \
    -framework Cocoa -framework SwiftUI -framework ApplicationServices \
    Sources/*.swift -o "$BUILD_DIR/PawShift-$ARCH"
done
lipo -create "$BUILD_DIR/PawShift-arm64" "$BUILD_DIR/PawShift-x86_64" -output "$APP/Contents/MacOS/PawShift"
cp Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi
xattr -dr com.apple.FinderInfo "$APP" 2>/dev/null || true
xattr -dr com.apple.ResourceFork "$APP" 2>/dev/null || true
codesign --force --sign - "$APP"
echo "Built: $APP"
