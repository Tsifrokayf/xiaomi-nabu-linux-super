{
  lib,
  buildLinux,
  src,
  enableGpuOc ? true,
  enableFastCharge ? true,
  ...
}@args:
let
  version = "7.4.0";
  localVer = "-nabu-super";

  basePatches = [
    {
      name = "0003-drm-msm-adreno-nabu-super-devfreq-boost";
      patch = ../kernel/patches/0003-drm-msm-adreno-nabu-super-devfreq-boost.patch;
    }
    {
      name = "0005-nvmem-qcom-spmi-sdam-fix-nvmem-size-for-offset-base";
      patch = ../kernel/patches/0005-nvmem-qcom-spmi-sdam-fix-nvmem-size-for-offset-base.patch;
    }
    {
      name = "0006-iio-light-add-nabu-virtual-als-bridge";
      patch = ../kernel/patches/0006-iio-light-add-nabu-virtual-als-bridge.patch;
    }
    {
      name = "0007-media-i2c-ov8856-demote-stream-readback-to-dev_dbg";
      patch = ../kernel/patches/0007-media-i2c-ov8856-demote-stream-readback-to-dev_dbg.patch;
    }
  ];

  fastChargePatches = lib.optionals enableFastCharge [
    {
      name = "0001-qcom-smb5-fast-charge-3a-and-faster-pd-ramp";
      patch = ../kernel/patches/0001-qcom-smb5-fast-charge-3a-and-faster-pd-ramp.patch;
    }
  ];

  gpuOcPatches = lib.optionals enableGpuOc [
    {
      name = "0002-arm64-dts-qcom-sm8150-nabu-gpu-692mhz-max-ddr-bw";
      patch = ../kernel/patches/0002-arm64-dts-qcom-sm8150-nabu-gpu-692mhz-max-ddr-bw.patch;
    }
    {
      name = "0004-arm64-dts-qcom-sm8150-nabu-gpu-thermal-90c";
      patch = ../kernel/patches/0004-arm64-dts-qcom-sm8150-nabu-gpu-thermal-90c.patch;
    }
  ];
in
buildLinux (
  (builtins.removeAttrs args [ "src" "enableGpuOc" "enableFastCharge" ])
  // {
    inherit version src;
    pname = "linux-nabu-super";
    modDirVersion = "${version}${localVer}";
    defconfig = "nabu_defconfig";
    enableCommonConfig = false;
    autoModules = false;
    ignoreConfigErrors = true;
    target = "Image.gz";
    buildDTBs = true;

    kernelPatches = fastChargePatches ++ basePatches ++ gpuOcPatches;

    extraMakeFlags = [
      "LOCALVERSION="
      "KCFLAGS=-mcpu=cortex-a76 -mtune=cortex-a76"
    ];

    structuredExtraConfig = with lib.kernel; {
      LOCALVERSION = freeform localVer;
      LOCALVERSION_AUTO = no;

      # Performance & ARM64 atomics
      CC_OPTIMIZE_FOR_PERFORMANCE = yes;
      ARM64_LSE_ATOMICS = yes;

      # Strip heavy debug/tracing overhead (huge syscall/FEX/Wayland speedup)
      SLUB_DEBUG = no;
      FTRACE = no;
      FUNCTION_TRACER = no;
      DYNAMIC_DEBUG = no;
      PM_DEBUG = no;
      SCHED_DEBUG = no;
      ATH10K_DEBUG = no;
      WWAN = no;
      MTD = no;

      # Firmware compression (allows loading newer qcom-firmware a630_sqe.fw.xz 0x016ee207)
      FW_LOADER_COMPRESS = yes;
      FW_LOADER_COMPRESS_XZ = yes;
      FW_LOADER_COMPRESS_ZSTD = yes;

      # Core SM8150 / Xiaomi Pad 5 boot & hardware
      EFI = yes;
      EFI_STUB = yes;
      BLK_DEV_INITRD = yes;
      RD_ZSTD = yes;
      ARCH_QCOM = yes;
      DRM_MSM = yes;
      DRM_PANEL_NOVATEK_NT36523 = yes;
      BACKLIGHT_KTZ8866 = yes;
      TOUCHSCREEN_NT36523_SPI = module;
      RTC_DRV_PM8XXX = yes;
      TYPEC_TCPM = yes;

      # sched_ext + eBPF + TCP BBR + ZRAM ZSTD + MGLRU
      DEBUG_INFO_BTF = yes;
      SCHED_CLASS_EXT = yes;
      BPF_JIT = yes;
      TCP_CONG_ADVANCED = yes;
      TCP_CONG_BBR = yes;
      DEFAULT_BBR = yes;
      NET_SCH_FQ = yes;
      NET_SCH_FQ_CODEL = yes;
      ZRAM = yes;
      ZRAM_BACKEND_ZSTD = yes;
      ZRAM_DEF_COMP_ZSTD = yes;
      LRU_GEN = yes;
      LRU_GEN_ENABLED = yes;

      # FEX-Emu / Proton / Flatpak / Gamepads
      BINFMT_MISC = yes;
      USERFAULTFD = yes;
      UHID = yes;
      INPUT_UINPUT = yes;
      HID_STEAM = module;
      HID_PLAYSTATION = module;
      HID_NINTENDO = module;
      JOYSTICK_XPAD = module;

      # Android APK runtimes (Valve Lepton + Waydroid): Rust Binder + BinderFS (Linux 7.4) + native EROFS
      RUST = yes;
      ANDROID_BINDER_IPC_RUST = yes;
      ANDROID_BINDER_DEVICES = freeform "binder,hwbinder,vndbinder";
      EROFS_FS = yes;
      EROFS_FS_XATTR = yes;
      EROFS_FS_POSIX_ACL = yes;
      EROFS_FS_SECURITY = yes;
      EROFS_FS_ZIP = yes;
      EROFS_FS_ZIP_LZMA = yes;
      EROFS_FS_ZIP_ZSTD = yes;
      EROFS_FS_ZIP_DEFLATE = yes;
      CRYPTO_LZ4 = yes;
      BLK_DEV_LOOP = yes;

      # Virtual IIO ALS bridge for Steam Game Mode native Adaptive Brightness
      NABU_VIRTUAL_ALS = yes;

      IKCONFIG = yes;
      IKCONFIG_PROC = yes;
    };

    extraMeta = {
      description = "Hardware-verified Linux 7.4 NabuSuper kernel for Xiaomi Pad 5 (nabu): 692MHz GPU + 8.37GB/s DDR, 33W PD/PPS, PMIC SDAM/RTC fix, Cortex-A76 debloat";
      platforms = [ "aarch64-linux" ];
    };
  }
)
