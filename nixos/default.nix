{ self, linux-nabu }:
{ config, lib, pkgs, ... }:
let
  cfg = config.hardware.xiaomi-nabu;
  inherit (lib) mkEnableOption mkOption mkIf mkDefault types optionalString;

  kernelPkg = pkgs.callPackage ./kernel.nix {
    src = linux-nabu;
    enableGpuOc = cfg.kernel.gpuOverclock;
    enableFastCharge = cfg.kernel.fastCharge33W;
  };
  toolsPkg = self.packages.${pkgs.system}.nabu-tools;
in
{
  options.hardware.xiaomi-nabu = {
    enable = mkOption {
      type = types.bool;
      default = true;
      description = "Enable Xiaomi Pad 5 (nabu / SM8150-AC) hardware support & NabuSuper optimizations.";
    };

    kernel = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Use our hardware-verified Linux 7.4 NabuSuper kernel & sm8150-xiaomi-nabu.dtb.";
      };
      gpuOverclock = mkOption {
        type = types.bool;
        default = true;
        description = "Enable stable 692 MHz Adreno 640 OC + 8.37 GB/s (+35%) DDR bandwidth + 87C passive thermal trip (3C buffer below 90C hot).";
      };
      fastCharge33W = mkOption {
        type = types.bool;
        default = true;
        description = "Enable 3.0 A PMIC FCC + 5s PD APSD patch and dynamic 33W LN8000 USB-PD PPS daemon (nabu-ppsd).";
      };
    };

    remoteproc.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Enable Qualcomm rmtfs + tqftpserv for ADSP/CDSP/SLPI/modem remote processors.";
    };

    wifiBtFactoryFirmware.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Auto-extract Xiaomi Pad 5 factory Wi-Fi RF BDF (+12 dBm) from modem_a/b and 2024 Bluetooth firmware from bluetooth_a/b.";
    };

    bluetoothLowLatency.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Enable low-latency Bluetooth gamepad stack (disable_ertm=1, kernel hidp, hidraw uaccess, BLE 7.5ms, HCI QoS 2.5ms, EV_ABS fuzz/flat=0).";
    };

    cpuIsolator.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Enable SM8150 Big+Prime (4-7) game isolation with dynamic Prime 7 steering and LITTLE (0-3) OS/UI offload.";
    };

    turnipFix.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Disable tu_override_uncached_as_cache_coherent (5.4x FPS fix on Adreno 640 non-coherent SMMU) and VR layers.";
    };

    videoIris.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Expose Qualcomm Iris V4L2 /dev/video-dec0 & /dev/video-enc0 symlinks and LIBVA_DRIVER_NAME=msm.";
    };

    audio.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Configure PipeWire QDSP6-aligned 480-frame (10ms) Hi-Res audio (0 xruns) and WirePlumber Bluetooth LDAC HQ / LC3 / SBC-XQ.";
    };

    memoryAndStorage.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Configure 6 GB RAM tuning (ZRAM ZSTD, THP=madvise, MGLRU min_ttl_ms=1000, BBR+FQ, UFS 3.1 queue, TasksMax=infinity).";
    };

    wifiShutdownWorkaround.enable = mkEnableOption "Unloading ath10k_snoc before shutdown/warm reboot if warm reboots hang";
  };

  config = mkIf cfg.enable {
    nixpkgs.hostPlatform = mkDefault "aarch64-linux";

    boot.kernelPackages = mkIf cfg.kernel.enable (mkDefault (pkgs.linuxPackagesFor kernelPkg));
    hardware.deviceTree = {
      enable = mkDefault true;
      name = mkDefault "qcom/sm8150-xiaomi-nabu.dtb";
    };
    boot.kernelParams = [
      "fbcon=rotate:1"
      "fw_devlink=permissive"
      "mem_sleep_default=s2idle"
      "audit=0"
    ];

    hardware.graphics.enable = mkDefault true;
    hardware.wirelessRegulatoryDatabase = mkDefault true;

    # Include early GPU (newer compressed SQE 0x016ee207 + GMU + OEM zap) & touch firmware
    boot.initrd.availableKernelModules = [ "spi-geni-qcom" "nt36523_ts" ];

    environment.systemPackages = [ toolsPkg ];
    environment.etc."nabu-super/device.env".source = ../common/etc/nabu-device.env;

    # Qualcomm remoteproc services
    systemd.services.rmtfs = mkIf cfg.remoteproc.enable {
      description = "Qualcomm Remote Filesystem Service";
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = "/dev/qcom_rmtfs_mem1";
      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.rmtfs} -r -P -s";
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };

    systemd.services.tqftpserv = mkIf cfg.remoteproc.enable {
      description = "Qualcomm QRTR TFTP Firmware Server";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = lib.getExe pkgs.tqftpserv;
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };

    # 33W USB-PD PPS Fast-Charge Controller
    systemd.services.nabu-ppsd = mkIf cfg.kernel.fastCharge33W {
      description = "Xiaomi Pad 5 (nabu) Dynamic 33W USB-PD PPS Fast-Charge Controller";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${toolsPkg}/libexec/nabu-super/nabu-ppsd";
        Restart = "always";
        RestartSec = 5;
        Nice = 5;
      };
    };

    # SLPI -> Virtual IIO Ambient Light Bridge (for Steam Game Mode Adaptive Brightness)
    systemd.services.nabu-als-bridge = mkIf cfg.remoteproc.enable {
      description = "Xiaomi Pad 5 (nabu) SLPI-to-IIO Ambient Light Bridge";
      wantedBy = [ "multi-user.target" ];
      after = [ "iio-sensor-proxy.service" "dbus.service" ];
      wants = [ "iio-sensor-proxy.service" ];
      unitConfig.ConditionPathExists = "/sys/devices/platform/nabu-virtual-als";
      serviceConfig = {
        Type = "simple";
        ExecStart = "${toolsPkg}/libexec/nabu-super/nabu-als-bridge";
        Restart = "on-failure";
        RestartSec = 3;
        Nice = 5;
      };
    };

    # Factory Wi-Fi BDF (+12 dBm) & 2024 Bluetooth firmware extractor
    systemd.services.nabu-wifi-bt-fw = mkIf cfg.wifiBtFactoryFirmware.enable {
      description = "Xiaomi Pad 5 (nabu) Factory Wi-Fi BDF & 2024 Bluetooth Firmware Extractor";
      wantedBy = [ "multi-user.target" ];
      before = [ "NetworkManager.service" "bluetooth.service" ];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${toolsPkg}/libexec/nabu-super/nabu-wifi-bt-fw";
        RemainAfterExit = true;
      };
    };

    # SM8150 Big+Prime CPU Isolator & BT HCI Low-Latency Daemon
    systemd.services.nabu-isolator = mkIf cfg.cpuIsolator.enable {
      description = "Xiaomi Pad 5 (nabu) SM8150 Big+Prime CPU Isolator & BT Low-Latency Daemon";
      wantedBy = [ "multi-user.target" ];
      after = [ "multi-user.target" "bluetooth.service" ];
      serviceConfig = {
        Type = "simple";
        Environment = "ARMADA_OPT_ENV=/etc/nabu-super/device.env";
        ExecStart = "${toolsPkg}/libexec/nabu-super/nabu-isolator";
        Restart = "always";
        RestartSec = 3;
        Nice = -5;
        OOMScoreAdjust = -500;
      };
    };

    systemd.services."user@".serviceConfig.Delegate = "cpu cpuset io memory pids";
    systemd.slices."system".sliceConfig = mkIf cfg.cpuIsolator.enable { AllowedCPUs = "0-3"; };

    # Optional warm-reboot Wi-Fi unload workaround
    systemd.services.nabu-wifi-shutdown = mkIf cfg.wifiShutdownWorkaround.enable {
      description = "Unload ath10k_snoc cleanly before shutdown/warm reboot";
      wantedBy = [ "shutdown.target" ];
      before = [ "shutdown.target" "umount.target" ];
      unitConfig = {
        DefaultDependencies = false;
        RefuseManualStart = true;
        ConditionPathExists = "/sys/module/ath10k_snoc";
      };
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${lib.getExe' pkgs.kmod "modprobe"} -r ath10k_snoc";
        TimeoutStartSec = "10s";
      };
    };

    # Turnip Adreno 640 5.4x FPS fix & Iris VA-API
    environment.sessionVariables =
      (lib.optionalAttrs cfg.turnipFix.enable {
        tu_override_uncached_as_cache_coherent = "false";
        STEAM_LAUNCH_WRAPPER_RPO = "0";
        STEAM_LAUNCH_WRAPPER_FDM = "0";
        VK_LOADER_LAYERS_DISABLE = "VK_LAYER_VALVE_rpo,VK_LAYER_VALVE_fdm_injection";
      })
      // (lib.optionalAttrs cfg.videoIris.enable {
        LIBVA_DRIVER_NAME = "msm";
      });

    # Bluetooth low-latency stack
    boot.extraModprobeConfig =
      (optionalString cfg.bluetoothLowLatency.enable ''
        options bluetooth disable_ertm=1
      '')
      + ''
        options ath10k_core skip_otp=y
      '';

    hardware.bluetooth.settings = mkIf cfg.bluetoothLowLatency.enable {
      General = { ControllerMode = "dual"; FastConnectable = true; };
      LE = { MinConnectionInterval = 6; MaxConnectionInterval = 6; ConnectionLatency = 0; ConnectionSupervisionTimeout = 300; };
      GATT = { Cache = "always"; NotifyMultiple = false; };
    };
    hardware.bluetooth.input = mkIf cfg.bluetoothLowLatency.enable {
      General = { IdleTimeout = 0; UserspaceHID = false; ClassicBondedOnly = true; LEAutoSecurity = true; };
    };
    systemd.services.bluetooth.serviceConfig = mkIf cfg.bluetoothLowLatency.enable {
      MemorySwapMax = 0; MemoryLow = "32M"; Nice = -10;
    };

    # 6 GB RAM, ZRAM ZSTD, BBR, UFS 3.1, TasksMax=infinity
    boot.kernel.sysctl = mkIf cfg.memoryAndStorage.enable {
      "vm.vfs_cache_pressure" = 50;
      "vm.compaction_proactiveness" = 0;
      "vm.stat_interval" = 10;
      "kernel.sched_autogroup_enabled" = 0;
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
      "net.ipv4.tcp_mtu_probing" = 1;
    };
    systemd.tmpfiles.rules = mkIf cfg.memoryAndStorage.enable [
      "w /sys/kernel/mm/transparent_hugepage/enabled - - - - madvise"
      "w /sys/kernel/mm/transparent_hugepage/defrag - - - - defer+madvise"
      "w /sys/kernel/mm/lru_gen/min_ttl_ms - - - - 1000"
      "w /sys/class/power_supply/qcom-battery/charge_control_start_threshold - - - - 0"
    ];
    zramSwap = mkIf cfg.memoryAndStorage.enable {
      enable = true; algorithm = "zstd"; memoryPercent = 100; priority = 100;
    };
    systemd.slices."user-".sliceConfig = mkIf cfg.memoryAndStorage.enable { TasksMax = "infinity"; };

    services.udev.extraRules = ''
      SUBSYSTEM=="misc", KERNEL=="dma_heap*", GROUP="video", MODE="0660"
      SUBSYSTEM=="iio", KERNEL=="iio:device*", ENV{ID_IIO_ACCEL_MOUNT_MATRIX}="0, 1, 0; -1, 0, 0; 0, 0, 1"
      ACTION=="add|change", SUBSYSTEM=="iio", KERNELS=="nabu-virtual-als", ENV{IIO_SENSOR_PROXY_TYPE}="", ENV{SYSTEMD_WANTS}=""
      # Hide Xiaomi Pad 5 Pogo-Pin keyboard touchpad (3206:3ffc, if01) from SDL2/Steam/Wine
      # so it cannot masquerade as a phantom DirectInput Joystick Id 0 (Gamescope/KWin use root seatd/logind).
      ACTION=="add|change", SUBSYSTEM=="input", KERNEL=="event*", ATTRS{id/vendor}=="3206", ATTRS{id/product}=="3ffc", ENV{ID_INPUT_TOUCHPAD}=="1", GROUP="root", MODE="0600", TAG-="uaccess", ENV{ID_INPUT_JOYSTICK}=""
    ''
    + (optionalString cfg.videoIris.enable ''
      SUBSYSTEM=="video4linux", ATTR{name}=="qcom-iris-decoder", SYMLINK+="video-dec0"
      SUBSYSTEM=="video4linux", ATTR{name}=="qcom-iris-encoder", SYMLINK+="video-enc0"
    '')
    + (optionalString cfg.bluetoothLowLatency.enable ''
      KERNEL=="hidraw*", SUBSYSTEM=="hidraw", KERNELS=="0005:*", TAG+="uaccess"
    '')
    + (optionalString cfg.memoryAndStorage.enable ''
      ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="none", ATTR{queue/iostats}="0", ATTR{queue/add_random}="0", ATTR{queue/rq_affinity}="2", ATTR{queue/nr_requests}="256", ATTR{queue/read_ahead_kb}="256"
    '');

    # PipeWire QDSP6 480-frame Hi-Res + WirePlumber Bluetooth LDAC HQ
    services.pipewire.extraConfig.pipewire."99-nabu-hires" = mkIf cfg.audio.enable {
      "context.properties" = {
        "default.clock.rate" = 48000;
        "default.clock.allowed-rates" = [ 44100 48000 88200 96000 192000 ];
        "default.clock.quantum" = 480;
        "default.clock.min-quantum" = 240;
        "default.clock.max-quantum" = 1920;
        "clock.power-of-two-quantum" = false;
      };
    };
    services.pipewire.wireplumber.extraConfig."60-nabu-bluez-hq" = mkIf cfg.audio.enable {
      "monitor.bluez.properties" = {
        "bluez5.enable-sbc-xq" = true;
        "bluez5.enable-msbc" = true;
        "bluez5.enable-hw-volume" = true;
        "bluez5.codecs" = [ "ldac" "lc3" "aac" "opus_05" "opus_05_51" "sbc_xq" "sbc" ];
      };
      "monitor.bluez.rules" = [
        {
          matches = [ { "device.name" = "~bluez_card.*"; } ];
          actions.update-props."bluez5.a2dp.ldac.quality" = "hq";
        }
      ];
    };
  };
}
