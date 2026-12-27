# SDX55M 5G Modem Bring-Up & One-Shot Bootstrap (`timelm`)

> **Status:** Working RF, SIM, 3GPP scan, **and live 4G LTE IPv6 data (`0%` packet loss)**. VoLTE/IMS and `ModemManager` `mhi_net` native integration remain work in progress.
> **Tested on:** LG V60 ThinQ 5G (`LM-V600TM`, slot `_b`), Linux `7.2.0` (`#102`), Mobian Plasma Mobile 6, `ModemManager 1.24.2`.

---

## Summary of What Works vs. What Is Pending

| Layer | Status | Verified Details |
|---|---|---|
| **Sahara / EFS / QRTR** | Working | Clean stock Android 13 `mdm1m9kefs{1,2,3}.img` restored to `/lib/firmware/qcom/sdx55m/efs{1,2,3}.bin`; real `ESN`, `IMEI`, `MEID` intact; QRTR node `3` online. |
| **SIM / UIM** | Working | `Card state: 'present'`, `Application state: 'ready'`, `Personalization state: 'ready'` after one-shot `qcrild` bootstrap. Proprietary LG DMI QMI `702` (`0x0600`, `cmd=0x035d`) confirms modem is **`NOT LOCKED`**. |
| **RF / 4G LTE Registration** | Working | Registered on live network (`CLARO DOM`, `37002`, `CS: attached`, `PS: attached`, `signal quality: 81%`, `RSSI -65 dBm`, `RSRP -98 dBm`, `SNR 4.0 dB`). |
| **3GPP Network Scan** | Working | `mmcli -m any --3gpp-scan` returns real nearby towers (`ALTICE` 2G/3G/4G + `CLARO DOM` 3G/4G). |
| **SMS** | Ready (untested E2E) | `supported storages: sm, me`, `default: me`. |
| **QMI WDA / WDS Control Plane** | Working | `wda-set-data-format` (`raw-ip`, **`qmap`**, `dl-max-datagrams=32`, `dl-datagram-max-size=16384`, `ep-type=pcie`, `ep-iface-number=4`), `wds-bind-mux-data-port` (`mux-id=1`), and `wds-start-network` (`ip-type=6`) succeed and return a live carrier IPv6 address, gateway, and DNS. |
| **Mobile Data Plane (4G LTE IPv6)** | **Working** | Verified end-to-end via [`userspace/bin/v60-lte-data.sh`](../userspace/bin/v60-lte-data.sh) over `rmnet0@mhi_hwip0` (`mhi_hwip0 mtu 16384`, `rmnet0 mtu 1500`): `ping6 2001:4860:4860::8888` **`3/3, 0% loss, 58.4–118.4 ms`**; carrier DNS **`2/2, 0% loss, 20.7–39.9 ms`**; **`curl -6 https://[2606:4700:4700::1111]/` → `HTTP 301` in `0.29–0.31 s`** (`RX: 6183 B / 10 pkts, TX: 3140 B / 16 pkts, 0 err, 0 drop`). Carrier IPv4 on this bearer returns `CallFailed` (IPv6-only bearer). Note: `ModemManager 1.24.2` still cannot bring up `mhi_net` natively (`Unsupported QMI kernel driver for 'net/mhi_hwip0': mhi_net`). |
| **Voice / VoLTE (IMS)** | **HAL Registered (WIP)** | LTE cell reports `Voice support: 'no'` and `IMS voice support: 'yes'`. After symlinking `vendor.lge.hardware.vss_ims@1.0-impl.so` into `/vendor/lib64/hw/` (and `runtime-bundle/lib64/hw/`), `vendor.lge.hardware.vss_ims@1.0-service` loads `libvss_ims_qcci.so` + `libvssims-impl.so`, registers on `/dev/binderfs/hwbinder`, and stays alive at **`0.0%` CPU / `0.0%` MEM**. Plasma Mobile still lacks a native VoLTE/IMS dialer stack. |
| **5G NR** | Untested | Current cell reports `5G NSA Available: 'no'`, `5G SA: 'none'`. |

---

## Why the One-Shot `qcrild` Bootstrap Works (0% Extra CPU)

Without initialization, the SDX55M modem leaves the USIM application in:
- `Application state: 'detected'`
- `Personalization state: 'unknown'`

This causes `ModemManager` to fail with `Couldn't get SIM lock status after 30 retries`.

Running stock Android's `hwservicemanager`, `servicemanager`, and `qcrild` for a few seconds with two minimal shims resolves this cleanly **without keeping Android daemons running**:

1. **`v60_mdm_shim.ko`** (signed with the kernel key): provides `/dev/mdm` and `/dev/mdm1` returning `ESOC_RUN_STATE` for `ESOC_GET_STATUS` / `ESOC_GET_ERR_FATAL`.
2. **`v60_android_shim.so`** (`-nostdlib`, loaded via `LD_PRELOAD`):
   - SELinux no-op hooks (`getcon`, `getpidcon`, `is_selinux_enabled`, `selinux_check_access`, etc.).
   - Bionic `prop_info`-layout property table (`ro.property_service.version=2`, `persist.vendor.radio.hw_mbn_loaded=1`, `persist.vendor.radio.sw_mbn_loaded=1`, `vendor.radio.qcril_pre_init_lock_held=0`, etc.) + `__system_property_read_callback`, `__system_property_serial`, and `__system_property_set` stub.
   - Wakelock bypass (`acquire_wake_lock` / `release_wake_lock` returning `0`, plus `grabPartialWakeLock`/`releaseWakeLock` no-ops) so `qcrild` does not block waiting on `android.system.suspend.ISystemSuspend/default`.
3. **One-shot lifecycle (`v60-sdx55-init.service`):**
   - Installed under `/opt/v60-ims-bridge/` (proprietary Android binaries are **not** stored in this repository).
   - Waits for QRTR node `3`.
   - If the USIM application is already `ready`, exits immediately.
   - Otherwise starts `hwservicemanager`, `servicemanager`, and `qcrild`, polls `qmicli --uim-get-card-status` until `Application state: 'ready'`, waits 2 s for NAS attach, kills all three Android processes (`0%` extra CPU / no busy-loop drain), and restarts `ModemManager`.

---

## Important Findings & Pitfalls

- **Do not keep `qcrild` running continuously:** one `DispatcherModul` thread spins at ~99% CPU in userspace. Stopping `qcrild` immediately after SIM initialization preserves both `SIM ready` and `LTE registered` with `0%` extra CPU.
- **Do not modify `lgeimg.mbn` or Android stock partitions:** keep stock `qcom/sdx55m/lgeimg.mbn` and read-only stock partitions (`ftm`, `modemst*`, `mdm1m9kefs*`, `persist`).
- **Do not force `wda-set-data-format=disabled,disabled` on `ep-iface-number=4` (`mhi_hwip0`) or `qmapv5` on `ep-iface-number=5` (`mhi_swip0`):** only `ep=4` and `ep=5` are valid PCIe endpoints (`ep=0..3,6` return `InvalidArgument`). Mismatching `qmap`/`disabled` causes `Device died` / `endpoint hangup` and requires a reboot.
- **Data-plane RX fix (`qmap`, `mtu 16384`, `ip6tables`):** Earlier `RX=0` tests were caused by a combination of `qmapv5` framing vs `qmap`, `mhi_hwip0` left at `mtu 1500` (leaving `rmnet0` at `1496` instead of `1500`), passing the gateway with `/64` suffix into `ip -6 route`, and Mobian's `ufw` `ip6 filter` `policy DROP`. Using `ul-protocol=qmap,dl-protocol=qmap,dl-max-datagrams=32,dl-datagram-max-size=16384` on `ep-type=pcie,ep-iface-number=4`, `ip link set mhi_hwip0 mtu 16384 up`, `ip link add link mhi_hwip0 name rmnet0 type rmnet mux_id 1`, `ip link set rmnet0 mtu 1500 up`, and scoped `ip6tables` rules on `rmnet0` yields immediate bidirectional LTE IPv6 traffic (`0%` packet loss).
- **`v60-sdx55-init.service` boot ordering:** Since the unit declares `Before=ModemManager.service`, `v60-sdx55-init.sh` must guard the `ModemManager` restart with `if systemctl is-active --quiet ModemManager; then systemctl restart --no-block ModemManager; fi` to avoid a 90 s systemd boot deadlock.
- **IPv6 firewall note (`ufw`):** on Mobian with `ufw` active, `table ip6 filter` has `policy drop` on both `INPUT` and `OUTPUT`. Testing IPv6 over `rmnet0` requires scoped rules (`OUTPUT -o rmnet0 -j ACCEPT` and `INPUT -i rmnet0 -j ACCEPT` or `conntrack --ctstate ESTABLISHED,RELATED`).

---

## Proprietary Files Required (Not Included in Git)

Extract from your own device's stock Android 13 backup (read-only):
- `vendor_a`: `qcrild`, `qmipriod`, `vendor.lge.hardware.vss_ims@1.0-service`, and their vendor shared libraries (plus `vendor_hwservice_contexts`).
- `system_a`: `hwservicemanager`, `servicemanager`, `plat_service_contexts`, `plat_hwservice_contexts`, `libhidl-gen-utils.so`, `android.hidl.token@1.0.so`, `libcrypto.so`, `libssl.so`, `libvintf.so`, `libbase.so`, `libutils.so`, `libhidlbase.so`, `liblog.so`, `libcutils.so`, `libc++.so`, `libvndksupport.so`, `libtinyxml2.so`, `libz.so`.
- `com.android.vndk.v30.apex`: `android.hardware.radio@1.{0..5}.so`, `android.hardware.radio.config@1.{0,1,2}.so`, `android.hardware.secure_element@1.{0,1,2}.so`.
- `com.android.i18n.apex`: `libicuuc.so`, `libicui18n.so`.

---

## Related Charging Stability Fix (`#98`)

During this session, the remaining PC USB connect/disconnect loop was traced to:
1. **`userspace/bin/v60-thermal-manager.sh`** (`b1ce855`): capped `usb_type=[Unknown]` at `1000000 uA` (1.0 A), causing repeated writes every 15 s when `AICL_STATUS` read `500000`. Now capped at `500000 uA`, matching stock `SDP_CURRENT_UA`.
2. **`drivers/power/supply/qcom_pm8150b_charger.c`** (kernel `#98`): removed the `USBIN_AICL_EN_BIT` toggle inside `smb5_set_current_limit()` and capped `POWER_SUPPLY_USB_TYPE_UNKNOWN` safely at `500 mA` instead of `max(apsd_ua, typec_ua)`. Verified live with `cc-state-change=0`, `vbus-change=0`, `attach-detach=0`, `usbin-plugin=0`, `usbin-icl-change=0`.
