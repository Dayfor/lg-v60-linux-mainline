# Optical Fingerprint Sensor Bring-Up (`EgisTec ET713`, `[FUERTE-05]`)

> **Status:** Kernel/hardware layers and Android HIDL HAL registration verified live (`0.0%` CPU). `/dev/qseecom` → `/dev/tee0` trustlet bridge and `libfprint` / `fprintd` integration remain work in progress.
> **Tested on:** LG V60 ThinQ 5G (`LM-V600TM`, slot `_b`), Linux `7.2.0` (`#102` + `boot-v60-104.img`), Mobian Plasma Mobile 6.

---

## Verified Hardware Stack

| Layer | Status | Verified Details |
|---|---|---|
| **DT Node & Regulators** | Working | `fingerprint_sensor_vdd` (`3.3 V`, `regulator-fixed`, `tlmm gpio26`, `vin-supply = <&vreg_bob>`), `egistec,et713` (`reset-gpios = <&tlmm 10>`, `irq-gpios = <&tlmm 23>`). |
| **Kernel Driver (`v60_et713.ko`)** | Working | Signed out-of-tree platform driver exposing **`/dev/esfp0`** (`10, 260`), stock `EGIS_IOC_MESSAGE` opcodes, **`IRQ 209` (`msmgpio 23 Edge et713-irq`)**, `vdd=ok`, and sysfs `fp_power` (`0 -> 1 -> 0` verified). |
| **QTEE (`/dev/tee0`)** | Working | `CONFIG_QCOM_TZMEM_MODE_SHMBRIDGE=y` + `CONFIG_QCOMTEE=m` (`qcom,sm8250` is not blacklisted in `qcom_tzmem.c`). Boots cleanly with `qcomtee: QTEE version 0.0.0` and **`/dev/tee0`** (`242, 0`). |
| **OLED Local HBM (`lhbm`)** | Working | Stock `FP LHBM` DCS commands (`53 20`, `51 06 A9`, `55 08 08 82 A8 1C 61 0A 90 04 00`, `55 08 00 ...`, `53 00`) added to `panel-lg-sw43103.c`. Sysfs `lhbm` verified `0 -> 1 -> 0` with zero DSI errors. |
| **Stock Trustlet** | Located | `egista.mdt` + `egista.b00..b07` (~3.5 MB) extracted read-only from stock Android 13 `modem_a.img`. |
| **Android HIDL HAL** | Registered live | `vendor.lge.hardware.biometrics.fingerprint@2.2-service` + `fingerprint.kona.so` + VINTF manifests (`manifest.xml`, `vendor.lge.hardware.biometrics.fingerprint@2.2-service.xml`) registered live on `hwbinder` with `hwservicemanager` (`0.0%` CPU, zero errors). |

---

## Remaining Work for Full Enrollment / Matching
1. **QSEECom → QTEE Bridge:** translate `libQSEEComAPI.so` (`/dev/qseecom`) calls to Linux `7.2` **`/dev/tee0`** (`qcomtee`) so `egista.*` can be loaded and invoked.
2. **Linux Biometrics Integration:** connect a `libfprint` / `fprintd` / PAM client to `IBiometricsFingerprint@2.1` + `lhbm` sysfs spot control.

---

## Proprietary Files Required (Not Included in Git)
- From stock Android 13 `vendor_a`: `bin/hw/vendor.lge.hardware.biometrics.fingerprint@2.2-service`, `lib64/hw/fingerprint.kona.so`, `lib64/vendor.lge.hardware.biometrics.fingerprint@2.{1,2}.so`, `lib64/libQSEEComAPI.so`, `etc/vintf/manifest.xml`, `etc/vintf/manifest/vendor.lge.hardware.biometrics.fingerprint@2.2-service.xml`.
- From stock Android 13 `system_a` / `com.android.vndk.v30.apex`: `android.hardware.biometrics.fingerprint@2.1.so`, `libhardware.so`, `libion.so`.
- From stock Android 13 `modem_a.img` (`image/`): `egista.mdt`, `egista.b00..b07`.
