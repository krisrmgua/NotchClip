#!/usr/bin/env bash
# Builds NotchClip.app into ./build, signed with the local certificate when available.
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

# The version comes from the latest release tag (v1.2.3), set by the release workflow when a merge request
# lands on main. The build number is the short commit hash, so every build can be told apart.
VERSION="$(git -C "$SCRIPT_DIR" describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null | sed 's/^v//' || true)"
VERSION="${VERSION:-0.0.0}"
BUILD="$(git -C "$SCRIPT_DIR" rev-parse --short HEAD 2>/dev/null || echo dev)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $BUILD" \
    "$BUNDLE_DIR/Contents/Info.plist"
echo "Version ${VERSION} (${BUILD})"
cp "$SCRIPT_DIR/Resources/NotchClip.icns" "$BUNDLE_DIR/Contents/Resources/NotchClip.icns"
printf "APPL????" > "$BUNDLE_DIR/Contents/PkgInfo"

# Sign with the stable local certificate when it exists, so the Keychain keeps recognising the app across
# rebuilds. Fall back to ad-hoc signing (which makes macOS ask for Keychain access again on every build).
SIGN_ID="NotchClip Local Signing"
if security find-identity -p codesigning | grep -q "$SIGN_ID"; then
    echo "Signing with ${SIGN_ID}..."
    codesign --force --sign "$SIGN_ID" --timestamp=none "$BUNDLE_DIR"
else
    echo "Signing (ad-hoc; create the '${SIGN_ID}' certificate to stop repeated Keychain prompts)..."
    codesign --force --sign - --timestamp=none "$BUNDLE_DIR"
fi

echo "Done: $BUNDLE_DIR"
