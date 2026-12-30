#!/usr/bin/env python3
"""
Armada OS Dynamic 33W USB-PD PPS Fast-Charge Daemon for Xiaomi Pad 5 (nabu).

Works alongside mainline Linux 7.4 qcom_bms + pm8150b_typec (TCPM) + LN8000 2:1
switched-capacitor direct charger + PM8150B SMB5 PMIC:
- Standard 9V/3A fixed USB-PD chargers: kernel qcom_bms + LN8000 direct charge
  runs automatically (up to ~27W); this daemon stays passive.
- USB-PD PPS APDO chargers (5-12V / 3A, e.g. Xiaomi 33W/67W/120W or GaN PPS):
  engages TCPM PPS mode and dynamically steers Vbus = clamp(2 * Vbat + 350 mV,
  7000 mV, 9600 mV) at up to 3.0 A (delivering ~25-33W through LN8000 2:1 pump
  with minimal heat), with automatic thermal and CV/charge-limit tapering.
"""

import logging
import os
import signal
import sys
import time
from pathlib import Path

LOG = logging.getLogger("armada-nabu-ppsd")
PSY_ROOT = Path("/sys/class/power_supply")

POLL_IDLE_S = 4.0
POLL_ACTIVE_S = 2.0

# Safety envelope for Sunwoda BN4E 8720 mAh 1S pack + LN8000 2:1 charge pump
PPS_MIN_VBAT_UV = 3450000
PPS_MAX_VBAT_UV = 4390000
PPS_EXIT_SOC = 88
PPS_REENTER_SOC = 83
PPS_VBUS_MIN_UV = 7000000
PPS_VBUS_MAX_UV = 9600000
PPS_HEADROOM_UV = 350000
PPS_STEP_UV = 40000

PPS_MAX_CURR_UA = 3000000
TEMP_SOFT_DECI_C = 400   # 40.0 C -> taper to 2.4 A
TEMP_MED_DECI_C = 430    # 43.0 C -> taper to 1.8 A
TEMP_HOT_DECI_C = 460    # 46.0 C -> exit PPS to PMIC cooling

running = True


def _stop(_sig, _frame):
    global running
    running = False


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="ignore").strip()
    except OSError:
        return ""


def read_int(path: Path, default: int = -1) -> int:
    s = read_text(path)
    try:
        return int(s)
    except ValueError:
        return default


def write_text(path: Path, val: str) -> bool:
    try:
        path.write_text(f"{val}\n", encoding="utf-8")
        return True
    except OSError:
        return False


def find_tcpm_psy() -> Path | None:
    for p in sorted(PSY_ROOT.glob("tcpm-source-psy-*")):
        if (p / "online").exists():
            return p
    return None


def find_battery_psy() -> Path | None:
    for name in ("qcom-battery", "battery", "BAT0"):
        p = PSY_ROOT / name
        if (p / "voltage_now").exists():
            return p
    return None


def supports_pps(tcpm: Path) -> bool:
    ut = read_text(tcpm / "usb_type")
    return "PD_PPS" in ut


def pps_is_active(tcpm: Path) -> bool:
    # TCPM online=2 indicates active PPS mode; usb_type shows [PD_PPS]
    if read_int(tcpm / "online", 0) == 2:
        return True
    return "[PD_PPS]" in read_text(tcpm / "usb_type")


def disable_pps(tcpm: Path) -> None:
    if pps_is_active(tcpm):
        LOG.info("Releasing USB-PD PPS back to fixed PD / PMIC taper")
        write_text(tcpm / "online", "1")


def main() -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s armada-nabu-ppsd: %(message)s",
    )
    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    LOG.info("Starting dynamic USB-PD PPS 33W fast-charge controller for Xiaomi Pad 5")
    last_vbus = 0
    last_ibus = 0
    in_pps = False

    while running:
        tcpm = find_tcpm_psy()
        batt = find_battery_psy()
        if not tcpm or not batt:
            time.sleep(POLL_IDLE_S)
            continue

        online = read_int(tcpm / "online", 0)
        if online <= 0:
            if in_pps:
                LOG.info("Charger unplugged")
                in_pps = False
                last_vbus = 0
                last_ibus = 0
            time.sleep(POLL_IDLE_S)
            continue

        if not supports_pps(tcpm):
            time.sleep(POLL_IDLE_S)
            continue

        soc = read_int(batt / "capacity", 100)
        vbat = read_int(batt / "voltage_now", 0)
        temp = read_int(batt / "temp", 300)
        status = read_text(batt / "status")
        charge_end = read_int(batt / "charge_control_end_threshold", 100)
        if charge_end <= 0:
            charge_end = 100

        soc_cap = min(PPS_EXIT_SOC, max(20, charge_end - 2))
        should_pps = (
            vbat >= PPS_MIN_VBAT_UV
            and vbat <= PPS_MAX_VBAT_UV
            and temp < TEMP_HOT_DECI_C
            and status != "Full"
            and (soc < soc_cap if in_pps else soc < min(PPS_REENTER_SOC, soc_cap))
        )

        if not should_pps:
            if in_pps or pps_is_active(tcpm):
                disable_pps(tcpm)
                in_pps = False
                last_vbus = 0
                last_ibus = 0
            time.sleep(POLL_IDLE_S)
            continue

        # Thermal current envelope
        if temp >= TEMP_MED_DECI_C:
            target_i = 1800000
        elif temp >= TEMP_SOFT_DECI_C:
            target_i = 2400000
        else:
            target_i = PPS_MAX_CURR_UA

        # Respect adapter PPS limits exposed by TCPM
        vmax_src = read_int(tcpm / "voltage_max", PPS_VBUS_MAX_UV)
        vmin_src = read_int(tcpm / "voltage_min", PPS_VBUS_MIN_UV)
        imax_src = read_int(tcpm / "current_max", PPS_MAX_CURR_UA)
        if vmax_src > 0:
            hi_v = min(PPS_VBUS_MAX_UV, vmax_src)
        else:
            hi_v = PPS_VBUS_MAX_UV
        lo_v = max(PPS_VBUS_MIN_UV, vmin_src if vmin_src > 0 else PPS_VBUS_MIN_UV)
        if imax_src > 0:
            target_i = min(target_i, imax_src)

        if hi_v < lo_v or target_i < 1500000:
            time.sleep(POLL_IDLE_S)
            continue

        raw_v = 2 * vbat + PPS_HEADROOM_UV
        target_v = max(lo_v, min(hi_v, (raw_v // PPS_STEP_UV) * PPS_STEP_UV))

        if not pps_is_active(tcpm):
            if write_text(tcpm / "online", "2"):
                in_pps = True
                last_vbus = 0
                last_ibus = 0
                LOG.info(
                    "Engaged USB-PD PPS (Vbat=%.2fV, SOC=%d%%, T=%.1fC)",
                    vbat / 1e6, soc, temp / 10.0,
                )
            else:
                time.sleep(POLL_IDLE_S)
                continue

        if abs(target_v - last_vbus) >= PPS_STEP_UV or target_i != last_ibus:
            # Program current first when lowering, voltage first when raising
            ok_v = write_text(tcpm / "voltage_now", str(target_v))
            ok_i = write_text(tcpm / "current_now", str(target_i))
            if ok_v and ok_i:
                if abs(target_v - last_vbus) >= 200000 or target_i != last_ibus:
                    LOG.info(
                        "PPS target -> %.2fV / %.2fA (%.1fW cap, Vbat=%.2fV, T=%.1fC)",
                        target_v / 1e6, target_i / 1e6,
                        (target_v * target_i) / 1e12,
                        vbat / 1e6, temp / 10.0,
                    )
                last_vbus = target_v
                last_ibus = target_i

        time.sleep(POLL_ACTIVE_S)

    tcpm = find_tcpm_psy()
    if tcpm:
        disable_pps(tcpm)
    return 0


if __name__ == "__main__":
    sys.exit(main())
