#!/usr/bin/env bash
set -euo pipefail

# Universal systemd Linux installer for Xiaomi Pad 5 (nabu) hardware & NabuSuper optimizations.
# Works on Fedora, Ubuntu, Debian, Arch Linux ARM, PostmarketOS (systemd), etc.
#
# Usage:
#   sudo ./common/install-generic.sh
#   ./common/install-generic.sh --destdir /path/to/staging
#   ENABLE_WIFI_SHUTDOWN=1 sudo ./common/install-generic.sh

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESTDIR=""
ENABLE_WIFI_SHUTDOWN="${ENABLE_WIFI_SHUTDOWN:-0}"

while [ $# -gt 0 ]; do
    case "$1" in
        --destdir) DESTDIR="${2:?missing destdir}"; shift 2 ;;
        --enable-wifi-shutdown) ENABLE_WIFI_SHUTDOWN=1; shift ;;
        *) echo "Usage: $0 [--destdir <dir>] [--enable-wifi-shutdown]" >&2; exit 2 ;;
    esac
done

if [ -z "$DESTDIR" ] && [ "$(id -u)" -ne 0 ]; then
    echo "ERROR: Run with sudo (or pass --destdir <dir>)." >&2
    exit 1
fi

inst() {
    local mode="$1" src="$2" dst="${DESTDIR}$3"
    mkdir -p "$(dirname "$dst")"
    install -m "$mode" "$src" "$dst"
}

echo "==> Installing xiaomi-nabu-linux-super hardware & optimization stack..."

# Daemons & CLI tools
inst 755 "$REPO_ROOT/common/bin/nabu-ppsd"          "/usr/libexec/nabu-super/nabu-ppsd"
inst 755 "$REPO_ROOT/common/bin/nabu-wifi-bt-fw"    "/usr/libexec/nabu-super/nabu-wifi-bt-fw"
inst 755 "$REPO_ROOT/common/bin/nabu-isolator"      "/usr/libexec/nabu-super/nabu-isolator"
inst 755 "$REPO_ROOT/common/bin/nabu-als-bridge"    "/usr/libexec/nabu-super/nabu-als-bridge"
inst 755 "$REPO_ROOT/common/bin/nabu-charge-status" "/usr/bin/nabu-charge-status"
inst 755 "$REPO_ROOT/common/bin/nabu-bypass"        "/usr/bin/nabu-bypass"
inst 755 "$REPO_ROOT/common/bin/nabu-status"        "/usr/bin/nabu-status"
inst 644 "$REPO_ROOT/common/etc/nabu-device.env"    "/etc/nabu-super/device.env"

# systemd services & drop-ins
inst 644 "$REPO_ROOT/common/systemd/nabu-ppsd.service"             "/etc/systemd/system/nabu-ppsd.service"
inst 644 "$REPO_ROOT/common/systemd/nabu-wifi-bt-fw.service"       "/etc/systemd/system/nabu-wifi-bt-fw.service"
inst 644 "$REPO_ROOT/common/systemd/nabu-isolator.service"         "/etc/systemd/system/nabu-isolator.service"
inst 644 "$REPO_ROOT/common/systemd/nabu-dsp-boot.service"         "/etc/systemd/system/nabu-dsp-boot.service"
inst 644 "$REPO_ROOT/common/systemd/nabu-als-bridge.service"       "/etc/systemd/system/nabu-als-bridge.service"
inst 644 "$REPO_ROOT/common/systemd/nabu-wifi-shutdown.service"    "/etc/systemd/system/nabu-wifi-shutdown.service"
inst 644 "$REPO_ROOT/common/systemd/hexagonrpcd-sdsp-slpi.conf"    "/etc/systemd/system/hexagonrpcd-sdsp.service.d/10-nabu-slpi.conf"
inst 644 "$REPO_ROOT/common/systemd/system.slice-little.conf"      "/etc/systemd/system/system.slice.d/10-nabu-little-cores.conf"
inst 644 "$REPO_ROOT/common/systemd/user-cpuset.conf"              "/etc/systemd/system/user@.service.d/10-nabu-cpuset-delegate.conf"
inst 644 "$REPO_ROOT/common/systemd/user-tasks.conf"               "/etc/systemd/system/user-.slice.d/90-nabu-tasks.conf"
inst 644 "$REPO_ROOT/common/systemd/bt-lowlat.conf"                "/etc/systemd/system/bluetooth.service.d/90-nabu-lowlat.conf"

# udev rules
for r in "$REPO_ROOT/common/udev/"*.rules; do
    inst 644 "$r" "/etc/udev/rules.d/$(basename "$r")"
done

# sysctl, tmpfiles, modprobe, environment, zram, bluetooth, pipewire, wireplumber
inst 644 "$REPO_ROOT/common/etc/sysctl.d/99-nabu-super.conf"            "/etc/sysctl.d/99-nabu-super.conf"
inst 644 "$REPO_ROOT/common/etc/tmpfiles.d/90-nabu-mm.conf"             "/etc/tmpfiles.d/90-nabu-mm.conf"
inst 644 "$REPO_ROOT/common/etc/modprobe.d/90-nabu-bt.conf"             "/etc/modprobe.d/90-nabu-bt.conf"
inst 644 "$REPO_ROOT/common/etc/modprobe.d/99-nabu-wifi.conf"           "/etc/modprobe.d/99-nabu-wifi.conf"
inst 644 "$REPO_ROOT/common/etc/modprobe.d/qcom-iris.conf"              "/etc/modprobe.d/qcom-iris.conf"
inst 644 "$REPO_ROOT/common/etc/environment.d/90-nabu-turnip-vaapi.conf" "/etc/environment.d/90-nabu-turnip-vaapi.conf"
inst 644 "$REPO_ROOT/common/etc/zram-generator/99-nabu-zram.conf"       "/etc/systemd/zram-generator.conf.d/99-nabu-zram.conf"
inst 644 "$REPO_ROOT/common/etc/bluetooth/main.conf"                    "/etc/bluetooth/main.conf"
inst 644 "$REPO_ROOT/common/etc/bluetooth/input.conf"                   "/etc/bluetooth/input.conf"
inst 644 "$REPO_ROOT/common/etc/pipewire/99-nabu-hires.conf"            "/etc/pipewire/pipewire.conf.d/99-nabu-hires.conf"
inst 644 "$REPO_ROOT/common/etc/wireplumber/60-nabu-bluez-hq.conf"      "/etc/wireplumber/wireplumber.conf.d/60-nabu-bluez-hq.conf"

# Remove stale uncompressed Adreno 640 SQE/GMU if compressed linux-firmware versions exist
if [ -f "${DESTDIR}/usr/lib/firmware/qcom/a630_sqe.fw.xz" ]; then
    rm -f "${DESTDIR}/usr/lib/firmware/qcom/a630_sqe.fw"
fi
if [ -f "${DESTDIR}/usr/lib/firmware/qcom/a640_gmu.bin.xz" ]; then
    rm -f "${DESTDIR}/usr/lib/firmware/qcom/a640_gmu.bin"
fi

if [ -z "$DESTDIR" ] && command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload
    systemctl enable --now nabu-wifi-bt-fw.service nabu-ppsd.service nabu-isolator.service nabu-dsp-boot.service nabu-als-bridge.service || true
    [ "$ENABLE_WIFI_SHUTDOWN" = "1" ] && systemctl enable nabu-wifi-shutdown.service || true
    sysctl --system >/dev/null 2>&1 || true
    systemd-tmpfiles --create /etc/tmpfiles.d/90-nabu-mm.conf 2>/dev/null || true
    udevadm control --reload-rules && udevadm trigger 2>/dev/null || true
fi

echo "==> Done! Reboot once for full effect (ZRAM, BlueZ hidp, Wi-Fi BDF, Turnip/VA-API)."
