Name:           xiaomi-nabu-super
Version:        1.0.0
Release:        1%{?dist}
Summary:        Xiaomi Pad 5 (nabu) hardware enablement & NabuSuper optimizations for Fedora
License:        MIT
URL:            https://github.com/Tsifrokayf/xiaomi-nabu-linux-super
BuildArch:      noarch

Requires:       python3
Requires:       systemd

%description
Distro-agnostic hardware enablement and performance tuning for Xiaomi Pad 5
(nabu / SM8150-AC) on Fedora Workstation, KDE, Sway, or Armada OS:
33W LN8000 USB-PD PPS fast charging daemon, automatic factory Wi-Fi BDF
(+12 dBm) and 2024 Bluetooth firmware extractor, SM8150 Big+Prime CPU
isolator, Adreno 640 Turnip 5.4x FPS fix, Qualcomm Iris V4L2 VA-API,
PipeWire QDSP6 480-frame Hi-Res audio + LDAC HQ, Bluetooth gamepad
low-latency, 6 GB ZRAM ZSTD / MGLRU, and UFS 3.1 queue tuning.

%install
./common/install-generic.sh --destdir %{buildroot}

%post
if [ -f /usr/lib/firmware/qcom/a630_sqe.fw.xz ]; then
    rm -f /usr/lib/firmware/qcom/a630_sqe.fw
fi
if [ -f /usr/lib/firmware/qcom/a640_gmu.bin.xz ]; then
    rm -f /usr/lib/firmware/qcom/a640_gmu.bin
fi
%systemd_post nabu-wifi-bt-fw.service nabu-ppsd.service nabu-isolator.service nabu-dsp-boot.service nabu-als-bridge.service
udevadm control --reload-rules 2>/dev/null || true

%preun
%systemd_preun nabu-wifi-bt-fw.service nabu-ppsd.service nabu-isolator.service nabu-dsp-boot.service nabu-als-bridge.service nabu-wifi-shutdown.service

%postun
%systemd_postun_with_restart nabu-ppsd.service nabu-isolator.service nabu-als-bridge.service

%files
%license LICENSE
%doc README.md README_EN.md
%config(noreplace) /etc/nabu-super/device.env
%{_bindir}/nabu-charge-status
%{_bindir}/nabu-bypass
%{_bindir}/nabu-status
/usr/libexec/nabu-super/
/etc/systemd/system/nabu-*.service
/etc/systemd/system/hexagonrpcd-sdsp.service.d/10-nabu-slpi.conf
/etc/systemd/system/system.slice.d/10-nabu-little-cores.conf
/etc/systemd/system/user@.service.d/10-nabu-cpuset-delegate.conf
/etc/systemd/system/user-.slice.d/90-nabu-tasks.conf
/etc/systemd/system/bluetooth.service.d/90-nabu-lowlat.conf
/etc/udev/rules.d/*.rules
/etc/sysctl.d/99-nabu-super.conf
/etc/tmpfiles.d/90-nabu-mm.conf
/etc/modprobe.d/90-nabu-bt.conf
/etc/modprobe.d/99-nabu-wifi.conf
/etc/modprobe.d/qcom-iris.conf
/etc/environment.d/90-nabu-turnip-vaapi.conf
/etc/systemd/zram-generator.conf.d/99-nabu-zram.conf
/etc/bluetooth/main.conf
/etc/bluetooth/input.conf
/etc/pipewire/pipewire.conf.d/99-nabu-hires.conf
/etc/wireplumber/wireplumber.conf.d/60-nabu-bluez-hq.conf
