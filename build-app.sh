#!/usr/bin/env bash
# Builds NotchClip.app into ./build. Ad-hoc signed for local use.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="NotchClip"
BUNDLE_DIR="$SCRIPT_DIR/build/${APP_NAME}.app"

echo "Building ${APP_NAME} (release)..."
swift build -c release --product "$APP_NAME"

BIN_PATH="$(swift build -c release --show-bin-path)/${APP_NAME}"

echo "Assembling ${BUNDLE_DIR}..."
rm -rf "$BUNDLE_DIR"
mkdir -p "$BUNDLE_DIR/Contents/MacOS" "$BUNDLE_DIR/Contents/Resources"
cp "$BIN_PATH" "$BUNDLE_DIR/Contents/MacOS/${APP_NAME}"
cp "$SCRIPT_DIR/Resources/Info.plist" "$BUNDLE_DIR/Contents/Info.plist"
cp "$SCRIPT_DIR/Resources/NotchClip.icns" "$BUNDLE_DIR/Contents/Resources/NotchClip.icns"
printf "APPL????" > "$BUNDLE_DIR/Contents/PkgInfo"

echo "Signing (ad-hoc)..."
codesign --force --sign - --timestamp=none "$BUNDLE_DIR"

echo "Done: $BUNDLE_DIR"
