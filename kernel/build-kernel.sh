#!/usr/bin/env bash
set -euo pipefail

# Reproducible Linux 7.4 NabuSuper Kernel Builder for Xiaomi Pad 5 (nabu)
# Works on ANY distro (Fedora, Ubuntu, Debian, Arch, NixOS devShell) — native ARM64 or cross-compile!
#
# Usage:
#   ./kernel/build-kernel.sh [output-dir]
#   ENABLE_GPU_OC=1 ENABLE_FAST_CHARGE=1 ./kernel/build-kernel.sh ./build

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$REPO_ROOT/build-kernel}"
KERNEL_REPO="${KERNEL_REPO:-https://github.com/Kumar-Jy/linux.git}"
KERNEL_BRANCH="${KERNEL_BRANCH:-nabu/7.4.y}"
ENABLE_GPU_OC="${ENABLE_GPU_OC:-1}"
ENABLE_FAST_CHARGE="${ENABLE_FAST_CHARGE:-1}"
LOCALVERSION="${LOCALVERSION:--nabu-super}"
JOBS="${JOBS:-$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)}"

SRC_DIR="$OUT_DIR/linux-src"
BUILD_DIR="$OUT_DIR/kbuild"
STAGE_DIR="$OUT_DIR/stage"
mkdir -p "$OUT_DIR" "$BUILD_DIR" "$STAGE_DIR"

if [ ! -d "$SRC_DIR/.git" ]; then
    echo "==> Cloning $KERNEL_REPO ($KERNEL_BRANCH)..."
    git clone --depth=1 --branch "$KERNEL_BRANCH" "$KERNEL_REPO" "$SRC_DIR"
else
    echo "==> Reusing $SRC_DIR (resetting to clean HEAD)..."
    git -C "$SRC_DIR" reset --hard HEAD
    git -C "$SRC_DIR" clean -fd
fi

echo "==> Applying verified NabuSuper kernel patches..."
PATCHES=(
    "0003-drm-msm-adreno-nabu-super-devfreq-boost.patch"
    "0005-nvmem-qcom-spmi-sdam-fix-nvmem-size-for-offset-base.patch"
    "0006-iio-light-add-nabu-virtual-als-bridge.patch"
    "0007-media-i2c-ov8856-demote-stream-readback-to-dev_dbg.patch"
)
if [ "$ENABLE_FAST_CHARGE" = "1" ]; then
    PATCHES=("0001-qcom-smb5-fast-charge-3a-and-faster-pd-ramp.patch" "${PATCHES[@]}")
fi
if [ "$ENABLE_GPU_OC" = "1" ]; then
    PATCHES+=("0002-arm64-dts-qcom-sm8150-nabu-gpu-692mhz-max-ddr-bw.patch" "0004-arm64-dts-qcom-sm8150-nabu-gpu-thermal-90c.patch")
fi
for p in "${PATCHES[@]}"; do
    echo "    + $p"
    git -C "$SRC_DIR" apply "$REPO_ROOT/kernel/patches/$p"
done

MAKE_ARGS=(ARCH=arm64 "O=$BUILD_DIR" "-j$JOBS")
if [ "$(uname -m)" != "aarch64" ] && [ "$(uname -m)" != "arm64" ]; then
    MAKE_ARGS+=(CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}")
fi

echo "==> Configuring nabu_defconfig + nabu-super.config..."
make -C "$SRC_DIR" "${MAKE_ARGS[@]}" nabu_defconfig
"$SRC_DIR/scripts/kconfig/merge_config.sh" -m -O "$BUILD_DIR" \
    "$BUILD_DIR/.config" "$REPO_ROOT/kernel/nabu-super.config"
"$SRC_DIR/scripts/config" --file "$BUILD_DIR/.config" \
    --set-str CONFIG_LOCALVERSION "$LOCALVERSION" \
    --disable CONFIG_LOCALVERSION_AUTO
make -C "$SRC_DIR" "${MAKE_ARGS[@]}" olddefconfig

echo "==> Building Image.gz, modules, and sm8150-xiaomi-nabu.dtb (Kryo-485 / Cortex-A76)..."
make -C "$SRC_DIR" "${MAKE_ARGS[@]}" \
    KCFLAGS="-mcpu=cortex-a76 -mtune=cortex-a76" \
    Image.gz modules qcom/sm8150-xiaomi-nabu.dtb

KREL="$(make -s -C "$SRC_DIR" "${MAKE_ARGS[@]}" kernelrelease)"
echo "==> Staging kernel payload ($KREL) into $STAGE_DIR..."
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/usr/lib/modules/$KREL/dtb/qcom" "$STAGE_DIR/boot"
make -C "$SRC_DIR" "${MAKE_ARGS[@]}" INSTALL_MOD_PATH="$STAGE_DIR/usr" INSTALL_MOD_STRIP=1 modules_install
cp -f "$BUILD_DIR/arch/arm64/boot/Image.gz" "$STAGE_DIR/usr/lib/modules/$KREL/vmlinuz"
cp -f "$BUILD_DIR/arch/arm64/boot/Image.gz" "$STAGE_DIR/boot/vmlinuz-$KREL"
cp -f "$BUILD_DIR/arch/arm64/boot/dts/qcom/sm8150-xiaomi-nabu.dtb" "$STAGE_DIR/usr/lib/modules/$KREL/dtb/qcom/sm8150-xiaomi-nabu.dtb"
cp -f "$BUILD_DIR/arch/arm64/boot/dts/qcom/sm8150-xiaomi-nabu.dtb" "$STAGE_DIR/boot/sm8150-xiaomi-nabu.dtb"

echo "$KREL" > "$OUT_DIR/kernel-release.txt"
tar -C "$STAGE_DIR" -czf "$OUT_DIR/nabu-super-kernel-$KREL.tar.gz" usr boot
ls -lh "$OUT_DIR/nabu-super-kernel-$KREL.tar.gz"
echo "==> Done! Extract into / on your Xiaomi Pad 5, run 'depmod -a $KREL', and regenerate initramfs/UKI."
