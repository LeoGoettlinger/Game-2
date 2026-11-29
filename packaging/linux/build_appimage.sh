#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
BINARY="${2:-builds/linux/ApexHorizon.x86_64}"
OUT_DIR="${3:-dist}"
APPIMAGETOOL="${4:-/tmp/appimagetool}"

mkdir -p "$OUT_DIR"
APPDIR="$(mktemp -d)/ApexHorizon.AppDir"
trap 'rm -rf "$(dirname "$APPDIR")"' EXIT

mkdir -p \
  "$APPDIR/usr/bin" \
  "$APPDIR/usr/share/applications" \
  "$APPDIR/usr/share/metainfo" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps" \
  "$APPDIR/usr/share/icons/hicolor/512x512/apps"

install -m 755 "$BINARY" "$APPDIR/usr/bin/ApexHorizon.x86_64"
if [ -f "builds/linux/cloudflared" ]; then
  install -m 755 "builds/linux/cloudflared" "$APPDIR/usr/bin/cloudflared"
fi
ln -sf "ApexHorizon.x86_64" "$APPDIR/usr/bin/apex-horizon"
install -m 644 packaging/linux/com.apexhorizon.ApexHorizon.desktop \
  "$APPDIR/com.apexhorizon.ApexHorizon.desktop"
install -m 644 packaging/linux/com.apexhorizon.ApexHorizon.desktop \
  "$APPDIR/usr/share/applications/com.apexhorizon.ApexHorizon.desktop"
install -m 644 packaging/linux/com.apexhorizon.ApexHorizon.metainfo.xml \
  "$APPDIR/usr/share/metainfo/com.apexhorizon.ApexHorizon.metainfo.xml"
install -m 644 packaging/linux/com.apexhorizon.ApexHorizon.metainfo.xml \
  "$APPDIR/usr/share/metainfo/com.apexhorizon.ApexHorizon.appdata.xml"
install -m 644 packaging/icons/icon_256.png \
  "$APPDIR/com.apexhorizon.ApexHorizon.png"
install -m 644 packaging/icons/icon_256.png \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps/com.apexhorizon.ApexHorizon.png"
install -m 644 packaging/icons/icon_512.png \
  "$APPDIR/usr/share/icons/hicolor/512x512/apps/com.apexhorizon.ApexHorizon.png"
ln -sf "com.apexhorizon.ApexHorizon.png" "$APPDIR/.DirIcon"

cat > "$APPDIR/AppRun" <<'EOF'
#!/usr/bin/env sh
HERE="$(dirname "$(readlink -f "$0")")"
exec "$HERE/usr/bin/ApexHorizon.x86_64" "$@"
EOF
chmod 755 "$APPDIR/AppRun"

OUT_AI="${OUT_DIR}/ApexHorizon-${VERSION}-linux-x86_64.AppImage"
ARCH=x86_64 "$APPIMAGETOOL" --appimage-extract-and-run "$APPDIR" "$OUT_AI"
chmod +x "$OUT_AI"
ls -lh "$OUT_AI"
echo "Built AppImage: $OUT_AI"
