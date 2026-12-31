# `xiaomi-nabu-linux-super` — Поддержка железа и ядро Linux 7.4 NabuSuper для Xiaomi Pad 5 (`nabu`) под любой дистрибутив

**[English](README_EN.md) | [Русский](README.md)**

Дистрибутиво-независимый аппаратный стек, **проверенное на живом железе mainline-ядро Linux 7.4 (`nabu/7.4.y`) с 7 патчами** и нативные пакеты/модули для запуска **NixOS, Arch Linux ARM, Ubuntu, Debian, Fedora** (GNOME, KDE Plasma, Sway, Hyprland и др.) на **Xiaomi Pad 5 (`nabu`, Snapdragon 860 / SM8150-AC, Adreno 640)** — **без привязки к Armada OS или Steam**.

> Нужен готовый SteamOS-подобный образ с Dual-Boot установщиком для Pad 5? → **[Tsifrokayf/armada-nabu](https://github.com/Tsifrokayf/armada-nabu)**  
> Нужен универсальный набор оптимизаций для портирования на *другие* ARM64-устройства? → **[Tsifrokayf/armada-arm64-opt](https://github.com/Tsifrokayf/armada-arm64-opt)**

---

## Что входит в пакет (проверено холодной загрузкой на реальном Pad 5)

### 1. Ядро Linux `7.4.y` NabuSuper (`kernel/`)
- На базе [Kumar-Jy/linux](https://github.com/Kumar-Jy/linux) (`nabu/7.4.y`), сборка под Kryo 485 (`-mcpu=cortex-a76 -mtune=cortex-a76`), вырезан тяжёлый дебаг/трассировка (`FTRACE`, `SLUB_DEBUG`, `DYNAMIC_DEBUG`, `ATH10K_DEBUG`, `audit=0`), включены **TCP BBR + FQ**, `sched_ext` + BTF, `ANDROID_BINDER_IPC_RUST` + `EROFS_FS` (для Waydroid/Lepton), ZRAM `zstd` + MGLRU, `FW_LOADER_COMPRESS_XZ`, полный набор геймпадов и USB-C gadget.
- **7 аппаратно проверенных патчей (`kernel/patches/`):**
  1. `0001-qcom-smb5-fast-charge-3a-and-faster-pd-ramp.patch` — PMIC FCC поднят с `1.95 А` до **`3.0 А`** (`+54%`), ускорен fallback USB-PD APSD с `15 с` до **`2.5 с`** (совместимость со сторонними USB-A 90–100 Вт и PD-повербанками).
  2. `0002-arm64-dts-qcom-sm8150-nabu-gpu-692mhz-max-ddr-bw.patch` — стабильный разгон Adreno 640 до **`692 МГц`** (`TURBO = 0x180`, `0` зависаний GPU) + ПСП DDR для GPU **`8.37 ГБ/с`** (`+35%`, 2092 МГц).
  3. `0003-drm-msm-adreno-nabu-super-devfreq-boost.patch` — `AdrenoBoost` devfreq (`polling_ms=15 мс`, `upthreshold=35%`, `downdifferential=15%`, удержание частоты перед idle `50 мс` вместо `1 мс`).
  4. `0004-arm64-dts-qcom-sm8150-nabu-gpu-thermal-90c.patch` — сбалансированные термопороги GPU: passive **`87°C`** / hot **`90°C`** (критический `110°C` не тронут; настраиваются на лету через `nabu-bypass thermal`).
  5. `0005-nvmem-qcom-spmi-sdam-fix-nvmem-size-for-offset-base.patch` — **фикс апстримного бага Linux 7.4 (`-ERANGE` / `-34`)** в `qcom-spmi-sdam`: полностью восстанавливает аппаратные часы **`/dev/rtc0`** (`rtc-pm8xxx`) и сохранение калибровки АКБ в **`qcom-fg`**.
  6. `0006-iio-light-add-nabu-virtual-als-bridge.patch` — виртуальный IIO-датчик освещённости (`CONFIG_NABU_VIRTUAL_ALS=y`) для слияния фронтальной камеры `ov8856` и заднего ALS.
  7. `0007-media-i2c-ov8856-demote-stream-readback-to-dev_dbg.patch` — переводит спам-лог старта потока `ov8856` в `dev_dbg`, очищая `dmesg` при работе автояркости.

### 2. Пользовательский аппаратный стек и оптимизации (`common/`)
- **Быстрая зарядка до 33 Вт, аппаратный Bypass и термолимиты (`nabu-ppsd`, `nabu-bypass`, `nabu-charge-status`):** динамический контроллер USB-PD PPS (`2 × Vbat + 0.35 В`, помпа LN8000 2:1, термо- и CV-контроль), плюс утилита `nabu-bypass` для аппаратного **обхода зарядки** (SMB5 `charge_control_end_threshold`, питание от USB-C без заряда АКБ), лимита заряда `55–100%` и ручного изменения термопорогов GPU (`65–92°C`) и CPU (`65–95°C`).
- **Двухсенсорная адаптивная яркость (`nabu-als-bridge` + `95-nabu-virtual-als.rules`):** использует минимальное разрешение фронтальной камеры `ov8856` как стабильный основной сенсор освещённости и объединяет его с задним датчиком у вспышки — убирает «прыжки» яркости.
- **Wi-Fi `+12 дБм` / `23 dBm` TX, PMTU и прошивка Bluetooth 2024 года (`nabu-wifi-bt-fw`):** автоизвлечение `bd_k82g.bin` из `modem_a/b` и свежей прошивки `BTFM.CHE.3.2.1-00244` + `crnv32.bin` из `bluetooth_a/b`; включён RFC 4821 `net.ipv4.tcp_mtu_probing=1`.
- **Чистка устаревшего микрокода Adreno 640:** убирает старый несжатый `a630_sqe.fw` (`0x016ee190`), чтобы ядро грузило актуальный `a630_sqe.fw.xz` (`0x016ee207`) + `GMU v2.0.261` из `linux-firmware`.
- **Изоляция ядер SM8150 (`nabu-isolator`):** тяжёлые приложения/игры на Big+Prime `4–7` с динамическим Prime-пиннингом (`CPU 7`), фон/ОС/IRQ/PipeWire на LITTLE `0–3`, 15-сек дебаунс, плюс утилита `nabu-status`.
- **Bluetooth низкой задержки (`92 Гц / 10–11 мс`) и чистый ввод:** `disable_ertm=1`, ядерный `hidp`, `/dev/hidraw*` `uaccess`, BLE `7.5 мс`, `HCI Sniff` выкл., `HCI_QoS_Setup = 2.5 мс`, `FlushTO = 10 мс`, UART `power=on` + IRQ на `CPU 3`, `EV_ABS fuzz=0 & flat=0`, плюс `98-nabu-hide-touchpad-joystick.rules` (скрывает фантомный джойстик чехла-клавиатуры `3206:3ffc`).
- **Звук, видео и графика:** PipeWire QDSP6 (`quantum=480` = `10 мс`, `0` xruns, `44.1–192 кГц`), WirePlumber **LDAC HQ / LC3 / SBC-XQ / AAC**, Qualcomm Iris VA-API (`/dev/video-dec0`, `LIBVA_DRIVER_NAME=msm`), фикс Adreno 640 Turnip `tu_override_uncached_as_cache_coherent=false` (`+5.4×` FPS в Proton/DXVK).
- **Память, UFS 3.1 и датчики:** `ZRAM zstd` 6 ГБ (`~5.5×`), `THP=madvise`, `MGLRU min_ttl_ms=1000`, `TasksMax=infinity`, `scheduler=none` на UFS 3.1, матрица акселерометра, `hexagonrpcd-sdsp` SLPI drop-in без гонок при загрузке, `95-nabu-charge-control.conf`, опциональный `nabu-wifi-shutdown.service`.

---

## Установка по дистрибутивам

### NixOS (`flake.nix` + `nixos/`)
Полноценный Flake с нашим патченным ядром Linux 7.4 и декларативными переключателями под каждую подсистему:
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
В `configuration.nix` при необходимости можно точечно включать/выключать опции:
```nix
hardware.xiaomi-nabu = {
  kernel.gpuOverclock = true;          # 692 MHz GPU + 8.37 GB/s DDR (false = стоковые частоты)
  kernel.fastCharge33W = true;         # 3.0 A PMIC FCC + демон 33W PPS
  wifiBtFactoryFirmware.enable = true; # автоизвлечение Wi-Fi BDF и BT FW 2024
  bluetoothLowLatency.enable = true;
  cpuIsolator.enable = true;
  audio.enable = true;                 # PipeWire QDSP6 480 + LDAC HQ
  videoIris.enable = true;             # /dev/video-dec0 + LIBVA_DRIVER_NAME=msm
  turnipFix.enable = true;
  wifiShutdownWorkaround.enable = false; # включить, если подвисает тёплый reboot на ath10k_snoc
};
```

### Arch Linux ARM (`packaging/arch/`)
Два готовых `PKGBUILD` — отдельно пользовательский стек и отдельно ядро:
```bash
git clone https://github.com/Tsifrokayf/xiaomi-nabu-linux-super.git
cd xiaomi-nabu-linux-super

# 1. Аппаратные демоны и оптимизации:
(cd packaging/arch/xiaomi-nabu-super && makepkg -si)

# 2. (Опционально) Сборка и установка ядра Linux 7.4 NabuSuper + DTB:
(cd packaging/arch/linux-nabu-super && makepkg -si)
```

### Ubuntu / Debian (`packaging/debian/`)
Сборка нативного `.deb`-пакета:
```bash
git clone https://github.com/Tsifrokayf/xiaomi-nabu-linux-super.git
cd xiaomi-nabu-linux-super
./packaging/debian/build-deb.sh ./dist
sudo apt install ./dist/xiaomi-nabu-super_1.0.0_arm64.deb
```

### Fedora Workstation / KDE / Sway (`packaging/rpm/`)
Сборка нативного `.rpm`-пакета:
```bash
rpmbuild -bb packaging/rpm/xiaomi-nabu-super.spec
# или прямая установка на любую systemd-систему:
sudo ./common/install-generic.sh
```

### Сборка ядра Linux 7.4 NabuSuper на любом дистрибутиве
```bash
# На ARM64 нативно или кросс-компиляцией с x86_64:
./kernel/build-kernel.sh ./build-kernel
# Без разгона GPU (только фиксы SDAM/RTC, AdrenoBoost и 3A зарядки):
ENABLE_GPU_OC=0 ./kernel/build-kernel.sh ./build-kernel
```

---

## Лицензия и благодарности

- Код модулей, скриптов и документации: **MIT** ([LICENSE](LICENSE)). Патчи ядра Linux: **GPL-2.0-only**.
- Основано на mainline-дереве [Kumar-Jy/linux](https://github.com/Kumar-Jy/linux) (`nabu/7.4.y`).
