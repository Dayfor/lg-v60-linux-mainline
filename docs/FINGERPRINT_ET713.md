# Optical Fingerprint Sensor Bring-Up (`EgisTec ET713`, `[FUERTE-05]`)

> **Status:** Kernel/hardware layers and Android HIDL HAL registration verified live (`0.0%` CPU). `/dev/qseecom` → `/dev/tee0` trustlet bridge and `libfprint` / `fprintd` integration remain work in progress.
> **Tested on:** LG V60 ThinQ 5G (`LM-V600TM`, slot `_b`), Linux `7.2.0` (`#107` + `boot-v60-109.img`), Mobian Plasma Mobile 6.

---

## Verified Hardware Stack

| Layer | Status | Verified Details |
|---|---|---|
| **DT Node & Regulators** | Working | `fingerprint_sensor_vdd` (`3.3 V`, `regulator-fixed`, `tlmm gpio26`, `vin-supply = <&vreg_bob>`), `egistec,et713` (`reset-gpios = <&tlmm 10>`, `irq-gpios = <&tlmm 23>`). |
| **Kernel Driver (`v60_et713.ko`)** | Working | Signed out-of-tree platform driver exposing **`/dev/esfp0`** (`10, 260`), stock `EGIS_IOC_MESSAGE` opcodes, **`IRQ 209` (`msmgpio 23 Edge et713-irq`)**, `vdd=ok`, and sysfs `fp_power` (`0 -> 1 -> 0` verified). |
| **Mainline QSEECOM (`#103`–`#107`)** | **Bound** | `CONFIG_QCOM_QSEECOM=y` + `{ .compatible = "lge,timelm" }` in `qcom_scm_qseecom_allowlist`. Boots cleanly with `qseecom: found qseecom with version 0x1402000` and `setting up client for qcom.tz.uefisecapp`. Verified live via `qcom_scm_qseecom_app_get_id()`: **`keymaster64` (`app_id=1`)**, **`qcom.tz.uefisecapp` (`app_id=4`)**, `egista` (`-ENOENT` until loaded). Added `qcom_scm_qseecom_app_start()` / `app_shutdown()` using mainline `qcom_scm_qseecom_call()` (no hang; `egista` load currently returns `-22` after ~8 ms TrustZone parse). |
| **QTEE (`/dev/tee0`)** | Working | `CONFIG_QCOM_TZMEM_MODE_SHMBRIDGE=y` + `CONFIG_QCOMTEE=m` (`qcom,sm8250` is not blacklisted in `qcom_tzmem.c`). Boots cleanly with `qcomtee: QTEE version 0.0.0` and **`/dev/tee0`** (`242, 0`). |
| **OLED Local HBM (`lhbm`)** | Working | Stock `FP LHBM` DCS commands (`53 20`, `51 06 A9`, `55 08 08 82 A8 1C 61 0A 90 04 00`, `55 08 00 ...`, `53 00`) added to `panel-lg-sw43103.c`. Sysfs `lhbm` verified `0 -> 1 -> 0` with zero DSI errors. |
| **Stock Trustlet** | Located | `egista.mdt` + `egista.b00..b07` (~3.5 MB) extracted read-only from stock Android 13 `modem_a.img`. |
| **Android HIDL HAL** | Registered live | `vendor.lge.hardware.biometrics.fingerprint@2.2-service` + `fingerprint.kona.so` + VINTF manifests (`manifest.xml`, `vendor.lge.hardware.biometrics.fingerprint@2.2-service.xml`) registered live on `hwbinder` with `hwservicemanager` (`0.0%` CPU, zero errors). |

---

## Verified Live QTEE (`qcomtee`) & QSEECOM SCM Probe (`7.2.0 #102`)
Probing `/dev/tee0` directly with `TEE_IOC_OBJECT_INVOKE` confirmed live TrustZone Mink IPC on SM8250:
- `ROOT` (`TEE_OBJREF_NULL`) `op=1` with `(UBUF_INPUT u32=0, OBJREF_OUTPUT)` returns a live `ClientEnv` (`obj=0`, `ret=0`).
- `ROOT` `op=5` (`QCOMTEE_ROOT_OP_REG_WITH_CREDENTIALS`) returns `ret=2` (`INVALID`) even when permitted for `CAP_SYS_ADMIN`, confirming SM8250 uses the `op=1` path rather than `op=5`.
- `ClientEnv.open` (`op=0`, `uid=0..255`) returns **6 live QTEE service objects**: `uid=3` (`CAppLoader`, `obj=1`), `uid=34` (`obj=2`), `uid=87` (`obj=3`), `uid=113` (`obj=4`), `uid=122` (`obj=5`), and `uid=143` (`obj=6`, `op=1 OB -> ret=0`).
- `CAppLoader` (`uid=3`) accepts the exact Mink IPC signatures for:
  - `loadFromBuffer` (`op=0`, `(UBUF_INPUT, OBJREF_OUTPUT)`) -> `ret=20` (`0x14`) even on 5-byte dummy input.
  - `loadFromRegion` (`op=1`, `(OBJREF_INPUT | QCOMTEE_OBJREF_FLAG_MEM, OBJREF_OUTPUT)`) with a 3.5 MB `TEE_IOC_SHM_ALLOC` region (`egista.elf`, reconstructed cleanly from `egista.mdt` + `egista.b00..b07`, 3,545,554 bytes) -> `ret=20` (`0x14`).
  - `loadEmbedded` (`op=2`, `(UBUF_INPUT name, OBJREF_OUTPUT)`) -> `ret=12` (`0xc`).
- **Verified `qcom_scm_qseecom_app_start()` matrix (`#107`, zero hang):**
  - `egista` tested with `mdt@0 + PT_LOAD@p_offset` (`3,545,554` / `3,538,294` B), contiguous (`3,540,518` / `3,533,258` B), and page-aligned (`3,553,802` / `3,546,542` B): all return **`-22`** (`~7–8 ms`).
  - Official 32-bit Qualcomm **`cmnlib`** (`mdt=20,228` B, `img=394,160` / `398,512` B) also returns **`-22`** (`~5 ms`), confirming the rejection is **not** specific to `egista` or segment alignment.
  - Note: `egista.mdt` matches `egista.b00 + egista.b01` byte-for-byte (`7,260 = 308 + 6,952`).
  - Stock `stock_dtb0.dts` shows `qseecom@82400000` (`0x3a00000`, `qcom,appsbl-qseecom-support`, `qcom,commonlib64-loaded-by-uefi`) and `smcinvoke@87900000` (`0x2200000`). Both `cmnlib` and `cmnlib64` were extracted read-only from `modem_a.img` into `/vendor/firmware_mnt/image/`.

## Userspace Call Chain (Stock Vendor)
```
vendor.lge.hardware.biometrics.fingerprint@2.2-service
  └─ fingerprint.kona.so
       └─ libRbsFlow.so  (/dev/esfp0 + dlopen /vendor/lib64/hw/libets_teeclient_v2.so)
            └─ libets_teeclient_v2.so  (only 4 QSEECom calls)
                 ├─ QSEECom_start_app
                 ├─ QSEECom_send_cmd
                 ├─ QSEECom_send_modified_cmd
                 └─ QSEECom_shutdown_app
```

---

## Remaining Work for Full Enrollment / Matching
1. **QSEECom → QTEE Trustlet Load:** resolve `CAppLoader` `ret=20` (`loadFromBuffer` / `loadFromRegion`) and implement the 4-function `libQSEEComAPI.so` shim (`start_app`, `send_cmd`, `send_modified_cmd`, `shutdown_app`).
2. **Linux Biometrics Integration:** connect a `libfprint` / `fprintd` / PAM client to `IBiometricsFingerprint@2.1` + `lhbm` sysfs spot control.

---

## Proprietary Files Required (Not Included in Git)
- From stock Android 13 `vendor_a`: `bin/hw/vendor.lge.hardware.biometrics.fingerprint@2.2-service`, `lib64/hw/fingerprint.kona.so`, `lib64/vendor.lge.hardware.biometrics.fingerprint@2.{1,2}.so`, `lib64/libQSEEComAPI.so`, `etc/vintf/manifest.xml`, `etc/vintf/manifest/vendor.lge.hardware.biometrics.fingerprint@2.2-service.xml`.
- From stock Android 13 `system_a` / `com.android.vndk.v30.apex`: `android.hardware.biometrics.fingerprint@2.1.so`, `libhardware.so`, `libion.so`.
- From stock Android 13 `modem_a.img` (`image/`): `egista.mdt`, `egista.b00..b07`.
