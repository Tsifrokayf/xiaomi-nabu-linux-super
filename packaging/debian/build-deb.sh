#!/usr/bin/env bash
set -euo pipefail

# Build a native Ubuntu / Debian (.deb) package for Xiaomi Pad 5 (nabu)
# Usage: ./packaging/debian/build-deb.sh [output-dir]

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT_DIR="${1:-$REPO_ROOT/dist}"
PKG_NAME="xiaomi-nabu-super"
PKG_VER="1.0.0"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ROOT="$STAGE/${PKG_NAME}_${PKG_VER}_arm64"
mkdir -p "$ROOT/DEBIAN" "$OUT_DIR"

"$REPO_ROOT/common/install-generic.sh" --destdir "$ROOT"

cat > "$ROOT/DEBIAN/control" <<EOF
Package: ${PKG_NAME}
Version: ${PKG_VER}
Section: utils
Priority: optional
Architecture: arm64
Maintainer: Tsifrokayf <https://github.com/Tsifrokayf/xiaomi-nabu-linux-super>
Depends: python3, systemd, udev
Recommends: bluez, pipewire, wireplumber, systemd-zram-generator
Description: Xiaomi Pad 5 (nabu) hardware enablement & NabuSuper optimizations
 Distro-agnostic hardware support and performance tuning for Xiaomi Pad 5:
 33W LN8000 USB-PD PPS fast charging daemon, automatic factory Wi-Fi BDF
 (+12 dBm) and 2024 Bluetooth firmware extractor, SM8150 Big+Prime CPU
 isolator, Adreno 640 Turnip 5.4x FPS fix, Qualcomm Iris V4L2 VA-API,
 PipeWire QDSP6 480-frame Hi-Res audio + LDAC HQ, Bluetooth gamepad
 low-latency, 6 GB ZRAM ZSTD / MGLRU, and UFS 3.1 queue tuning.
EOF

cat > "$ROOT/DEBIAN/conffiles" <<'EOF'
/etc/nabu-super/device.env
EOF

cat > "$ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ -f /usr/lib/firmware/qcom/a630_sqe.fw.xz ]; then
    rm -f /usr/lib/firmware/qcom/a630_sqe.fw
fi
if [ -f /usr/lib/firmware/qcom/a640_gmu.bin.xz ]; then
    rm -f /usr/lib/firmware/qcom/a640_gmu.bin
fi
systemctl daemon-reload 2>/dev/null || true
systemctl enable nabu-wifi-bt-fw.service nabu-ppsd.service nabu-isolator.service nabu-dsp-boot.service nabu-als-bridge.service 2>/dev/null || true
udevadm control --reload-rules 2>/dev/null || true
sysctl --system >/dev/null 2>&1 || true
echo "==> xiaomi-nabu-super installed! Reboot once for full effect, then run: nabu-status"
EOF

cat > "$ROOT/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
systemctl disable --now nabu-ppsd.service nabu-isolator.service nabu-wifi-bt-fw.service nabu-wifi-shutdown.service nabu-als-bridge.service 2>/dev/null || true
EOF

chmod 755 "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/prerm"
OUT_DEB="$OUT_DIR/${PKG_NAME}_${PKG_VER}_arm64.deb"
dpkg-deb --build --root-owner-group "$ROOT" "$OUT_DEB"
ls -lh "$OUT_DEB"
