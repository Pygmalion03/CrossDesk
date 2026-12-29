#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$MACOS_DIR/build"
APP_BUNDLE="$BUILD_DIR/CrossDesk.app"
VERSION="${CROSSDESK_VERSION:-2.0.0}"
DMG_NAME="CrossDesk-${VERSION}-macOS.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
STAGING_DIR="$BUILD_DIR/dmg-staging"

if [ ! -d "$APP_BUNDLE" ]; then
    "$SCRIPT_DIR/build-app.sh"
fi

echo "==> Staging DMG payload..."
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_BUNDLE" "$STAGING_DIR/CrossDesk.app"
ln -s /Applications "$STAGING_DIR/Applications"

echo "==> Creating compressed disk image $DMG_PATH..."
hdiutil create \
    -volname "CrossDesk" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGING_DIR"
echo "==> Created: $DMG_PATH"
