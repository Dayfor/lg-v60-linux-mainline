# LG Dual Screen Accessory & Qi Wireless EPP (`[FUERTE-07]` / `[FUERTE-10]`)

> **Verification status:** Hardware peripherals (LG Dual Screen case and 9V/12V Qi EPP charging pad) are no longer available for physical end-to-end testing. This document records the completed mainline groundwork and exact stock references so both features can be verified or extended immediately if hardware is attached later.

---

## 1. LG Dual Screen Case (`[FUERTE-07]`)

### Already Present in Mainline
- **Cover attach detection:** `gpio-keys-cover` is wired in `sm8250-lge-timelm.dts` and registers IRQ **`Dual Screen Cover Attach`** (`msmgpio 121 Edge`, active in `/proc/interrupts`).
- **USB-C DisplayPort / HBR3:** `v60-dp-mode`, `v60-hdmi-dock`, and `v60-display-ctl.py` already drive external DisplayPort Alt-Mode output over USB-C.

### Stock Kernel References (`kernel_lge_sm8250`)
- **`drivers/soc/qcom/lge/power/dd/lge_dd.c` / `lge_dd.h`:** Dual Screen power/detect state machine and charging coordination.
- **`drivers/input/keyboard/hall_ic.c`:** Hall-effect hinge/lid sensor reporting `SWITCH_NAME` / `state` uevents (`open` / `closed` / `360°`).
- **Secondary panel / touch:** connected over the Dual Screen's internal USB-C DisplayPort + HID bridge; requires physical attachment to capture USB VID:PID descriptors and verify KWin multi-output rotation.

---

## 2. Qi Wireless Fast Charging (`[FUERTE-10]`, `IDT P9222`)

### Completed in Mainline
- **Driver:** `drivers/power/supply/idtp9222_charger.c` (built and signed as `idtp9222_charger.ko.zst`).
- **Stock-aligned 9V EPP negotiation:** writes `REG_ADDR_VOUT` (`0x003C`) with `epp_voltage_uv / 100000` when `wlc->midpower` is active, matching LG stock `idtp9222-charger.c`.
- **FOD tables & telemetry:** parses `fod_bpp` / `fod_epp` from DT and exposes `wireless` power supply (`online`, `status`, `voltage_now`, `current_now`, `charging_enabled`).
- **USB + Qi mutual exclusion (`[PWR-14]`):** `userspace/bin/v60-thermal-manager.sh` automatically disables wireless charging whenever USB-C is online and pauses charging at `>= 46 °C` or `charge_control_end_threshold`.

### Remaining Verification (Requires Physical Pad)
- Measure real negotiated VOUT/IADC on a 9V/12V EPP Qi pad under sustained thermal load.
