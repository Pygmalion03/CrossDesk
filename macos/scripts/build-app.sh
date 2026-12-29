#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$MACOS_DIR/build"
APP_BUNDLE="$BUILD_DIR/CrossDesk.app"
VERSION="${CROSSDESK_VERSION:-2.0.1}"
BUILD_NUMBER="${CROSSDESK_BUILD_NUMBER:-1}"
BUNDLE_ID="dev.crossdesk.app"

echo "==> Building CrossDesk (release) via SwiftPM..."
cd "$MACOS_DIR"
swift build -c release --product CrossDesk

BIN_PATH="$(swift build -c release --show-bin-path)/CrossDesk"
if [ ! -x "$BIN_PATH" ]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/CrossDesk"
chmod +x "$APP_BUNDLE/Contents/MacOS/CrossDesk"

ICON_SRC="$MACOS_DIR/Resources/AppIcon.icns"
HAS_ICON=0
if [ -f "$ICON_SRC" ]; then
    cp "$ICON_SRC" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
    HAS_ICON=1
fi

python3 - "$APP_BUNDLE/Contents/Info.plist" "$BUNDLE_ID" "$VERSION" "$BUILD_NUMBER" "$HAS_ICON" <<'PY'
from pathlib import Path
import plistlib
import sys

plist_path = Path(sys.argv[1])
bundle_id = sys.argv[2]
version = sys.argv[3]
build_number = sys.argv[4]
has_icon = sys.argv[5] == "1"

info = {
    "CFBundleIdentifier": bundle_id,
    "CFBundleName": "CrossDesk",
    "CFBundleDisplayName": "CrossDesk",
    "CFBundleExecutable": "CrossDesk",
    "CFBundlePackageType": "APPL",
    "CFBundleVersion": build_number,
    "CFBundleShortVersionString": version,
    "LSMinimumSystemVersion": "14.0",
    "LSUIElement": True,
    "NSAppSleepDisabled": True,
    "NSHighResolutionCapable": True,
    "NSLocalNetworkUsageDescription": (
        "CrossDesk discovers and connects to your paired Windows PC over your local network "
        "to switch displays, sync volume, stream stereo audio, and provide built-in mouse, "
        "keyboard, and clipboard sharing."
    ),
}
if has_icon:
    info["CFBundleIconFile"] = "AppIcon"

plist_path.write_bytes(plistlib.dumps(info))
PY

echo "==> Code signing $APP_BUNDLE..."
SIGN_IDENTITY="${CROSSDESK_SIGN_IDENTITY:-}"
if [ -n "$SIGN_IDENTITY" ]; then
    codesign --force --options runtime --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
elif security find-identity -p codesigning 2>/dev/null | grep -Fq '"CrossDesk Local Dev"'; then
    echo "    Using local keychain certificate: CrossDesk Local Dev (preserves TCC Accessibility across rebuilds)"
    codesign --force --sign "CrossDesk Local Dev" "$APP_BUNDLE"
else
    codesign --force --identifier "$BUNDLE_ID" --sign - "$APP_BUNDLE"
fi

codesign --verify --strict --verbose=2 "$APP_BUNDLE"
echo "==> Done: $APP_BUNDLE"
