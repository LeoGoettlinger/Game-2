#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
APP_ZIP="${2:-builds/macos/ApexHorizon.zip}"
OUT_DIR="${3:-dist}"

mkdir -p "$OUT_DIR"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_DIR"' EXIT

unzip -q "$APP_ZIP" -d "$STAGE_DIR"

# Locate exported .app bundle and standardize its display name
FOUND_APP="$(find "$STAGE_DIR" -maxdepth 2 -name "*.app" | head -n 1)"
if [ -z "$FOUND_APP" ]; then
  echo "ERROR: No .app bundle found inside $APP_ZIP"
  exit 1
fi

DMG_ROOT="$STAGE_DIR/dmg_root"
mkdir -p "$DMG_ROOT"
mv "$FOUND_APP" "$DMG_ROOT/Apex Horizon.app"

# Ensure crisp multi-resolution custom .icns icon is embedded in bundle Resources
if [ -f "packaging/icons/icon.icns" ]; then
  mkdir -p "$DMG_ROOT/Apex Horizon.app/Contents/Resources"
  cp "packaging/icons/icon.icns" "$DMG_ROOT/Apex Horizon.app/Contents/Resources/icon.icns"
fi

# Ad-hoc sign so Apple Silicon Macs launch cleanly
codesign --force --deep --sign - "$DMG_ROOT/Apex Horizon.app"

# Standard macOS drag-and-drop Applications shortcut
ln -s /Applications "$DMG_ROOT/Applications"

OUT_DMG="${OUT_DIR}/ApexHorizon-${VERSION}-macos-universal.dmg"
rm -f "$OUT_DMG"

hdiutil create \
  -volname "Apex Horizon" \
  -srcfolder "$DMG_ROOT" \
  -ov \
  -format UDZO \
  "$OUT_DMG"

ls -lh "$OUT_DMG"
echo "Built macOS DMG: $OUT_DMG"
