#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:-1.0.0}"
BINARY="${2:-builds/linux/ApexHorizon.x86_64}"
OUT_DIR="${3:-dist}"

mkdir -p "$OUT_DIR"
PKG_DIR="$(mktemp -d)"
trap 'rm -rf "$PKG_DIR"' EXIT

mkdir -p \
  "$PKG_DIR/DEBIAN" \
  "$PKG_DIR/opt/apex-horizon" \
  "$PKG_DIR/usr/bin" \
  "$PKG_DIR/usr/share/applications" \
  "$PKG_DIR/usr/share/metainfo" \
  "$PKG_DIR/usr/share/icons/hicolor/512x512/apps" \
  "$PKG_DIR/usr/share/icons/hicolor/256x256/apps" \
  "$PKG_DIR/usr/share/icons/hicolor/128x128/apps" \
  "$PKG_DIR/usr/share/icons/hicolor/64x64/apps"

install -m 755 "$BINARY" "$PKG_DIR/opt/apex-horizon/ApexHorizon.x86_64"
if [ -f "builds/linux/cloudflared" ]; then
  install -m 755 "builds/linux/cloudflared" "$PKG_DIR/opt/apex-horizon/cloudflared"
fi

cat > "$PKG_DIR/usr/bin/apex-horizon" <<'EOF'
#!/usr/bin/env sh
exec /opt/apex-horizon/ApexHorizon.x86_64 "$@"
EOF
chmod 755 "$PKG_DIR/usr/bin/apex-horizon"

install -m 644 packaging/linux/com.apexhorizon.ApexHorizon.desktop \
  "$PKG_DIR/usr/share/applications/com.apexhorizon.ApexHorizon.desktop"
install -m 644 packaging/linux/com.apexhorizon.ApexHorizon.metainfo.xml \
  "$PKG_DIR/usr/share/metainfo/com.apexhorizon.ApexHorizon.metainfo.xml"
install -m 644 packaging/icons/icon_512.png \
  "$PKG_DIR/usr/share/icons/hicolor/512x512/apps/com.apexhorizon.ApexHorizon.png"
install -m 644 packaging/icons/icon_256.png \
  "$PKG_DIR/usr/share/icons/hicolor/256x256/apps/com.apexhorizon.ApexHorizon.png"
install -m 644 packaging/icons/icon_128.png \
  "$PKG_DIR/usr/share/icons/hicolor/128x128/apps/com.apexhorizon.ApexHorizon.png"
install -m 644 packaging/icons/icon_64.png \
  "$PKG_DIR/usr/share/icons/hicolor/64x64/apps/com.apexhorizon.ApexHorizon.png"

INSTALLED_SIZE=$(du -sk "$PKG_DIR" | cut -f1)

cat > "$PKG_DIR/DEBIAN/control" <<EOF
Package: apex-horizon
Version: ${VERSION}
Section: games
Priority: optional
Architecture: amd64
Installed-Size: ${INSTALLED_SIZE}
Depends: libc6 (>= 2.31), libx11-6, libxcursor1, libxinerama1, libxi6, libxrandr2, libgl1, libasound2 | libpulse0
Maintainer: Apex Horizon Studios <dev@apexhorizon.game>
Homepage: https://github.com/LeoGoettlinger/Game-2
Description: Stylized 3D Arcade Drift and Circuit Racing Game
 Apex Horizon is a stylized 3D arcade-drift circuit racer built with Godot 4.
 Features 4 circuits, 5 unlockable 3D vehicles, Grand Prix Championship,
 Time Trial Ghost Replays, and full keyboard/gamepad support.
EOF

OUT_DEB="${OUT_DIR}/ApexHorizon-${VERSION}-linux-amd64.deb"
dpkg-deb --root-owner-group --build "$PKG_DIR" "$OUT_DEB"
dpkg-deb --info "$OUT_DEB"
echo "Built DEB package: $OUT_DEB"
