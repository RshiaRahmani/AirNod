#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_NAME="iHeadAction.app"
APP_DIR="$BUILD_DIR/$APP_NAME"
DMG_NAME="iHeadAction.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
STAGE_DIR="$BUILD_DIR/dmg-staging"

echo "==> Building release binaries..."
cd "$ROOT_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
APP_BIN="$BIN_DIR/IHeadActionApp"
CLI_BIN="$BIN_DIR/ihead-action"

if [[ ! -f "$APP_BIN" || ! -f "$CLI_BIN" ]]; then
  echo "Error: Release binaries not found in $BIN_DIR" >&2
  exit 1
fi

echo "==> Assembling $APP_NAME..."
rm -rf "$APP_DIR" "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$APP_BIN" "$APP_DIR/Contents/MacOS/IHeadActionApp"
cp "$CLI_BIN" "$APP_DIR/Contents/MacOS/ihead-action"
cp "$ROOT_DIR/Resources/App-Info.plist" "$APP_DIR/Contents/Info.plist"
chmod +x "$APP_DIR/Contents/MacOS/IHeadActionApp" "$APP_DIR/Contents/MacOS/ihead-action"

ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR"

SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/{print $2; exit}')"
if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "==> Signing $APP_NAME with $SIGN_IDENTITY..."
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
else
  echo "==> Ad-hoc signing $APP_NAME..."
  codesign --force --deep --sign - "$APP_DIR"
fi

echo "==> Creating $DMG_NAME..."
mkdir -p "$STAGE_DIR"
cp -R "$APP_DIR" "$STAGE_DIR/"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "iHeadAction" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGE_DIR"
echo "==> Done! Created:"
echo "    App: $APP_DIR"
echo "    DMG: $DMG_PATH"
