# `xiaomi-nabu-linux-super` — Multi-Distro Hardware Support & Linux 7.4 NabuSuper Kernel for Xiaomi Pad 5 (`nabu`)

**[English](README_EN.md) | [Русский](README.md)**

Distro-agnostic hardware enablement, **live-hardware-verified mainline Linux 7.4 (`nabu/7.4.y`) with 7 patches**, and native packages/modules for running **NixOS, Arch Linux ARM, Ubuntu, Debian, or Fedora** (GNOME, KDE Plasma, Sway, Hyprland, etc.) on **Xiaomi Pad 5 (`nabu`, Snapdragon 860 / SM8150-AC, Adreno 640)** — **completely independent of Armada OS or Steam**.

> Looking for a turnkey SteamOS-like Armada OS image & Dual-Boot installer for Pad 5? → **[Tsifrokayf/armada-nabu](https://github.com/Tsifrokayf/armada-nabu)**  
> Looking for a universal optimization kit for porting to *other* ARM64 devices? → **[Tsifrokayf/armada-arm64-opt](https://github.com/Tsifrokayf/armada-arm64-opt)**

---

## What's Included (Cold-Boot Verified on Real Xiaomi Pad 5 Hardware)

### 1. Linux `7.4.y` NabuSuper Kernel (`kernel/`)
- Built from [Kumar-Jy/linux](https://github.com/Kumar-Jy/linux) (`nabu/7.4.y`), compiled for Kryo 485 (`-mcpu=cortex-a76 -mtune=cortex-a76`), stripped of heavy debug/tracing overhead (`FTRACE`, `SLUB_DEBUG`, `DYNAMIC_DEBUG`, `ATH10K_DEBUG`, `audit=0`), with **TCP BBR + FQ**, `sched_ext` + BTF, `ANDROID_BINDER_IPC_RUST` + `EROFS_FS` (for Waydroid/Lepton), ZRAM `zstd` + MGLRU, `FW_LOADER_COMPRESS_XZ`, full gamepad drivers, and USB-C gadget networking.
- **7 Hardware-Verified Kernel Patches (`kernel/patches/`):**
  1. `0001-qcom-smb5-fast-charge-3a-and-faster-pd-ramp.patch` — raises PMIC FCC from `1.95 A` → **`3.0 A`** (`+54%`) and cuts USB-PD APSD fallback from `15 s` → **`2.5 s`** (cleanly detects non-PPS USB-A 90–100W bricks & USB-C PD powerbanks).
  2. `0002-arm64-dts-qcom-sm8150-nabu-gpu-692mhz-max-ddr-bw.patch` — stable **`692 MHz`** Adreno 640 OC (`TURBO = 0x180`, 0 hangchecks) + **`8.37 GB/s`** (`+35%`, 2092 MHz) GPU DDR interconnect bandwidth.
  3. `0003-drm-msm-adreno-nabu-super-devfreq-boost.patch` — responsive `AdrenoBoost` devfreq (`polling_ms=15 ms`, `upthreshold=35%`, `downdifferential=15%`, `50 ms` idle hold instead of `1 ms`).
  4. `0004-arm64-dts-qcom-sm8150-nabu-gpu-thermal-90c.patch` — balanced GPU thermal curve: passive **`87°C`** / hot **`90°C`** (critical `110°C` untouched; tunable live via `nabu-bypass thermal`).
  5. `0005-nvmem-qcom-spmi-sdam-fix-nvmem-size-for-offset-base.patch` — **fixes upstream Linux 7.4 `-ERANGE` (`-34`) bug** in `qcom-spmi-sdam`, restoring hardware RTC **`/dev/rtc0`** (`rtc-pm8xxx`) and **`qcom-fg`** battery capacity/cycle persistence.
  6. `0006-iio-light-add-nabu-virtual-als-bridge.patch` — virtual IIO ambient light sensor (`CONFIG_NABU_VIRTUAL_ALS=y`) for dual-sensor fusion (front `ov8856` camera + rear ALS).
  7. `0007-media-i2c-ov8856-demote-stream-readback-to-dev_dbg.patch` — demotes `ov8856` stream start readback spam to `dev_dbg` for clean `dmesg` during adaptive brightness polling.

### 2. Userspace Hardware Stack & Optimizations (`common/`)
- **Up to 33W Fast Charging, Hardware Bypass & Thermal Limits (`nabu-ppsd`, `nabu-bypass`, `nabu-charge-status`):** dynamic USB-PD PPS controller (`2 × Vbat + 0.35 V`, LN8000 2:1 charge pump, thermal & CV tapering), plus `nabu-bypass` CLI for hardware SMB5 **Bypass Charging** (USB-C power without charging the battery), `55–100%` charge limit, and live GPU (`65–92°C`) / CPU (`65–95°C`) thermal limit tuning.
- **Dual-Sensor Adaptive Brightness (`nabu-als-bridge` + `95-nabu-virtual-als.rules`):** samples the front `ov8856` camera at minimal resolution as the primary stable light sensor fused with the rear flash-side ALS to eliminate brightness flickering.
- **`+12 dBm` / `23 dBm` TX Wi-Fi, PMTU & 2024 Bluetooth Firmware (`nabu-wifi-bt-fw`):** auto-extracts Xiaomi Pad 5 factory `bd_k82g.bin` from `modem_a/b` and 2024 `BTFM.CHE.3.2.1-00244` + `crnv32.bin` from `bluetooth_a/b`; enables RFC 4821 `net.ipv4.tcp_mtu_probing=1`.
- **Adreno 640 SQE Microcode Fix:** removes stale uncompressed `a630_sqe.fw` (`0x016ee190`) so the kernel loads `linux-firmware`'s newer `a630_sqe.fw.xz` (`0x016ee207`) + `GMU v2.0.261`.
- **SM8150 Core Isolator (`nabu-isolator`):** isolates games/heavy apps to Big+Prime `4–7` with dynamic Prime `CPU 7` steering, offloads OS/IRQ/PipeWire to LITTLE `0–3`, 15s debounce, plus `nabu-status` CLI.
- **Ultra-Low-Latency Bluetooth Gamepads (`92 Hz / 10–11 ms`) & Clean Input:** `disable_ertm=1`, kernel `hidp`, `/dev/hidraw*` `uaccess`, BLE `7.5 ms`, `HCI Sniff` off, `HCI_QoS_Setup = 2.5 ms`, `FlushTO = 10 ms`, UART `power=on` + IRQ on `CPU 3`, `EV_ABS fuzz=0 & flat=0`, plus `98-nabu-hide-touchpad-joystick.rules` (hides Xiaomi keyboard-cover phantom touchpad joystick `3206:3ffc`).
- **Audio, Video & Graphics:** PipeWire QDSP6 (`quantum=480` = `10 ms`, `0` xruns, `44.1–192 kHz`), WirePlumber **LDAC HQ / LC3 / SBC-XQ / AAC**, Qualcomm Iris VA-API (`/dev/video-dec0`, `LIBVA_DRIVER_NAME=msm`), Adreno 640 Turnip `tu_override_uncached_as_cache_coherent=false` (`+5.4×` FPS in Proton/DXVK).
- **Memory, UFS 3.1 & Sensors:** `6 GB ZRAM zstd` (`~5.5×`), `THP=madvise`, `MGLRU min_ttl_ms=1000`, `TasksMax=infinity`, UFS `scheduler=none`, accelerometer mount matrix, boot-race-safe `hexagonrpcd-sdsp` SLPI drop-in, `95-nabu-charge-control.conf`, optional `nabu-wifi-shutdown.service`.

---

## Installation by Distribution

### NixOS (`flake.nix` + `nixos/`)
Complete NixOS Flake with our patched Linux 7.4 kernel and granular toggles per subsystem:
```nix
# flake.nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    xiaomi-nabu.url = "github:Tsifrokayf/xiaomi-nabu-linux-super";
  };

  outputs = { nixpkgs, xiaomi-nabu, ... }: {
    nixosConfigurations.nabu = nixpkgs.lib.nixosSystem {
      system = "aarch64-linux";
      modules = [
        xiaomi-nabu.nixosModules.xiaomi-nabu
        ./configuration.nix
      ];
    };
  };
}
```
Customize options in `configuration.nix`:
```nix
hardware.xiaomi-nabu = {
  kernel.gpuOverclock = true;          # 692 MHz GPU + 8.37 GB/s DDR (set false for stock clocks)
  kernel.fastCharge33W = true;         # 3.0 A PMIC FCC + 33W PPS daemon
  wifiBtFactoryFirmware.enable = true; # auto-extract factory Wi-Fi BDF & 2024 BT FW
  bluetoothLowLatency.enable = true;
  cpuIsolator.enable = true;
  audio.enable = true;                 # PipeWire QDSP6 480 + LDAC HQ
  videoIris.enable = true;             # /dev/video-dec0 + LIBVA_DRIVER_NAME=msm
  turnipFix.enable = true;
  wifiShutdownWorkaround.enable = false; # enable if warm reboots hang on ath10k_snoc
};
```

### Arch Linux ARM (`packaging/arch/`)
Two split `PKGBUILD` recipes — userspace hardware stack + patched Linux 7.4 kernel:
```bash
git clone https://github.com/Tsifrokayf/xiaomi-nabu-linux-super.git
cd xiaomi-nabu-linux-super

# 1. Hardware daemons & optimizations:
(cd packaging/arch/xiaomi-nabu-super && makepkg -si)

# 2. (Optional) Build & install Linux 7.4 NabuSuper kernel + DTB:
(cd packaging/arch/linux-nabu-super && makepkg -si)
```

### Ubuntu / Debian (`packaging/debian/`)
Build & install a native `.deb` package:
```bash
git clone https://github.com/Tsifrokayf/xiaomi-nabu-linux-super.git
cd xiaomi-nabu-linux-super
./packaging/debian/build-deb.sh ./dist
sudo apt install ./dist/xiaomi-nabu-super_1.0.0_arm64.deb
```

### Fedora Workstation / KDE / Sway (`packaging/rpm/`)
Build a native `.rpm` or run the generic installer:
```bash
rpmbuild -bb packaging/rpm/xiaomi-nabu-super.spec
# or direct install on any systemd Linux distro:
sudo ./common/install-generic.sh
```

### Standalone Kernel Build (Any Distro)
```bash
./kernel/build-kernel.sh ./build-kernel
# Stock GPU clocks (keeps SDAM/RTC fix, AdrenoBoost, and 3A fast charging):
ENABLE_GPU_OC=0 ./kernel/build-kernel.sh ./build-kernel
```

---

## License & Credits

- Modules, scripts, and documentation: **MIT** ([LICENSE](LICENSE)). Linux kernel patches: **GPL-2.0-only**.
- Built on [Kumar-Jy/linux](https://github.com/Kumar-Jy/linux) (`nabu/7.4.y`).
