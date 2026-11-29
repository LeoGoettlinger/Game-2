#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-2.0.0}"
INPUT_PATH="${2:-builds/macos/RacingLegends.zip}"
OUT_DIR="${3:-dist}"

mkdir -p "$OUT_DIR"
STAGE_DIR="$(pwd)/builds/macos/dmg_stage"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"
trap 'rm -rf "$STAGE_DIR"' EXIT

DMG_ROOT="$STAGE_DIR/dmg_root"
mkdir -p "$DMG_ROOT"

if [ -d "$INPUT_PATH" ]; then
  cp -R "$INPUT_PATH" "$DMG_ROOT/Racing Legends.app"
elif [ -f "$INPUT_PATH" ]; then
  UNZIP_DIR="$STAGE_DIR/unzipped"
  mkdir -p "$UNZIP_DIR"
  unzip -q "$INPUT_PATH" -d "$UNZIP_DIR"
  FOUND_APP="$(find "$UNZIP_DIR" -maxdepth 2 -name "*.app" -type d | head -n 1)"
  if [ -z "$FOUND_APP" ]; then
    echo "ERROR: No .app bundle found inside $INPUT_PATH"
    ls -la "$UNZIP_DIR"
    exit 1
  fi
  mv "$FOUND_APP" "$DMG_ROOT/Racing Legends.app"
else
  echo "ERROR: Input path not found: $INPUT_PATH"
  exit 1
fi

# Ensure crisp multi-resolution custom .icns icon and universal cloudflared binary are embedded in bundle Resources
mkdir -p "$DMG_ROOT/Racing Legends.app/Contents/Resources"
if [ -f "packaging/icons/icon.icns" ]; then
  cp "packaging/icons/icon.icns" "$DMG_ROOT/Racing Legends.app/Contents/Resources/icon.icns"
fi
if [ -f "builds/macos/cloudflared" ]; then
  install -m 755 "builds/macos/cloudflared" "$DMG_ROOT/Racing Legends.app/Contents/Resources/cloudflared"
fi

# Clear extended attributes & ad-hoc sign so Apple Silicon Macs launch cleanly
xattr -cr "$DMG_ROOT/Racing Legends.app" || true
codesign --force --deep --sign - "$DMG_ROOT/Racing Legends.app"

# Standard macOS drag-and-drop Applications shortcut
ln -s /Applications "$DMG_ROOT/Applications"

OUT_DMG="${OUT_DIR}/RacingLegends-${VERSION}-macos-universal.dmg"
rm -f "$OUT_DMG"

# Retry hdiutil create up to 3 times to avoid macOS runner Spotlight/APFS transient locks
CREATED=0
for attempt in 1 2 3; do
  echo "Creating DMG (attempt ${attempt}/3)..."
  if hdiutil create \
    -volname "Racing Legends" \
    -srcfolder "$DMG_ROOT" \
    -fs HFS+ \
    -ov \
    -format UDZO \
    "$OUT_DMG"; then
    CREATED=1
    break
  fi
  sleep 3
done

if [ "$CREATED" -ne 1 ]; then
  echo "ERROR: hdiutil create failed after 3 attempts"
  exit 1
fi

ls -lh "$OUT_DMG"
echo "Built macOS DMG: $OUT_DMG"
