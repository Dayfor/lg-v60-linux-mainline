# Hardware Technical Notes — LG V60 ThinQ (`timelm` / SM8250)

Key hardware findings and architectural decisions documented to prevent regressions:

## 1. OLED Panel (`sw43103` / `DSI-1`) & Clock Tree
- **NEVER** run `kscreen-doctor output.DSI-1.disable`: MDSS/DSI hangs with `enc35 intf1 ctl start interrupt wait failed` until reboot. To blank the internal panel while docked over HDMI/DP (`v60-hdmi-dock`), set `/sys/class/backlight/ae94000.dsi.0/brightness` to `0` (`80-v60-backlight.rules`).
- **`dsi0_phy_pll_out_*` imbalance resolved (`#91–#92`):** removed the 3 orphan-parented clocks (`BYTE0_CLK`, `BYTE0_INTF_CLK`, `PCLK0_CLK`) from `simple-framebuffer`, tracked `xfer_link_clk_enabled` in `dsi_host.c`, and added a generic guard in `__clk_set_parent_after` (`drivers/clk/clk.c`) instead of clock-name `strncmp` workarounds.

## 2. USB-C PD Charging (`PM8150B` SMB5), Fuel Gauge (`qcom_fg`), Qi (`IDT P9222`) & Thermals
- **Stock LG current limits (`kernel_lge_sm8250/drivers/power/supply/qcom/smb5-lib.h`):** `SDP = 500 mA`, `CDP = 1500 mA`, `DCP = 1500 mA`, `HVDCP = 3000 mA`. Always verify against stock before changing charging thresholds.
- **`sink-pdos` (`sm8250-lge-timelm.dts`):** advertises only `5V/3A` and `9V/2A` (removed `12V/2A` to prevent PMIC over-voltage/brownout). `USBIN_ADAPTER_ALLOW_CFG` uses `USBIN_ADAPTER_ALLOW_5V_TO_9V`.
- **`qcom_pmic_typec_pdphy.c` (`#96`):** `PMIC_PDPHY_SIG_TX_IRQ` now calls `tcpm_pd_transmit_complete(..., TCPC_TX_SUCCESS)`, matching stock LG `qpnp-pdphy.c` and eliminating the 10.3 s USB disconnect/reconnect loop.
- **`qcom_pm8150b_charger.c` (`#90–#93`):**
  - `FLOAT_VOLTAGE_CFG` (`0x70`) programmed from DTS `voltage_max_design_uv` (`4.45 V`).
  - Hardware **JEITA** soft limits (`0x90`), `384 min` fast-charge safety timer (`0xA2`), and PMIC charging watchdog (`0x651`/`0x653`) enabled on plugin (disables charging on kernel freeze without forcing power-off; `smb5_handle_wdog_bark` pets cleanly without spamming `power_supply_changed`).
  - Exposes `charge_control_end_threshold` (50–100%).
- **`qcom_fg.c` (`#94–#95`):**
  - Uses a **Coulomb counter (`∫ I dt` over `5000 mAh`)** with charging polarization compensation (`160 mΩ`) and gentle relaxed-OCV drift correction (`|I| < 200 mA`).
  - Uncalibrated `BATT_MONOTONIC_SOC` is used only as a last-resort fallback (no longer overrides `ocv_soc`).
  - `Charging` status hysteresis avoids flapping on brief PC USB ripples (`-50..-150 mA`).
- **Qi wireless (`idtp9222_charger.c`):** adds stock-aligned `REG_ADDR_VOUT` 9V EPP write (`epp_voltage_uv / 100000`). `v60-thermal-manager.sh` enforces USB+Qi mutual exclusion and pauses charging at `>= 46 °C` (resumes `<= 43 °C`).
- **`pm8150b-thermal` (`sm8250-lge-timelm.dts`):** passive `cooling-maps` at `85 °C` (`cdevs=30`) throttling `cpu4`/`cpu7`/`gpu` as kernel backup alongside `skin-thermal` (`cdevs=60`).

## 3. CPU, GPU (`Adreno 650`), BWMON & UFS Reset
- **Real Adreno 650 ACD enabled (`[KPERF-02]`):** extracted stock `qcom,opp-acd-level` from `stock_dtb0.dts` (`0x802b5ffd` for 525–800 MHz, `0xa02b5ffd` for 305–400 MHz), wired `qcom,qmp = <&aoss_qmp>;` on `&gmu`, and removed `msm.disable_acd=1`.
- **Hardware BWMON:** `llcc_bwmon: pmu@9091000` (up to `10437000 kBps` / 2736 MHz LPDDR5) and `cpu_bwmon: pmu@90b6400` (up to `15258000 kBps` / 1000 MHz LLCC).
- **`UFS_RESET` via official `pinctrl` (`#91`):** replaced `ioremap(0x0f5b8000)` in `ufs-qcom.c` with `reset-assert`/`reset-deassert` pinctrl states in `sm8250-lge-timelm.dts` plus an `oe_bit == -1` guard in `drivers/pinctrl/qcom/pinctrl-msm.c` (prevents shift-out-of-bounds UB).
- **Kernel tuning (`timelm_defconfig`):** `CONFIG_NTSYNC=y` (`/dev/ntsync`), `CONFIG_HZ_300=y`, `CONFIG_UCLAMP_BUCKETS_COUNT=20`, `CONFIG_ZRAM_DEF_COMP_LZ4=y`, `CONFIG_SCHED_CLUSTER=y`, `CONFIG_LRU_GEN=y`, `CONFIG_CPU_IDLE_GOV_TEO=y`, `CONFIG_TCP_CONG_BBR=y`.
- **Hardening:** `CONFIG_FORTIFY_SOURCE=y`, `CONFIG_HARDENED_USERCOPY=y`, `CONFIG_SLAB_FREELIST_RANDOM=y`, `CONFIG_SLAB_FREELIST_HARDENED=y`, `CONFIG_INIT_ON_ALLOC_DEFAULT_ON=y`.

## 4. Wi-Fi (`ath11k`), Bluetooth (`QCA6390`), NFC & SDX55M 5G Modem
- **Wi-Fi / PCIe:** `pcie_aspm = powersupersave` or `power/control = auto` on PCIe causes `ath11k_pci` drops and `mhi-pci-generic` resume failures. `60-v60-pcie-pm.rules` keeps `0000:*` and `0002:*` `on`; `80-v60-wifi-powersave.conf` sets `wifi.powersave = 2`.
- **NFC (`nfc0`):** `nxp,nxp-nci-i2c` at `&i2c1` (`0x28`), exposed via netlink as `/sys/class/nfc/nfc0` (no `/dev/nfc*` char device on mainline `PF_NFC`).
- **SDX55M 5G Modem (`[FUERTE-09]`):**
  - `v60-sdx55-rfsd` serves TFTP RFS (`instance 3`) and `v60-sdx55-efssave` captures `IMGEFS1`/`IMGEFS2` devcoredumps atomically via `mktemp /run/sdx55m_efs_sync.XXXXXX`.
  - `qcom/sdx55m/lgeimg.mbn` (`image_id = 50`, loaded by `drivers/bus/mhi/host/sahara.c:224`) holds the carrier NTCODE (`"1","310,260,FFFFFFFF,FFFFFFFF,FF"`). Modifying it to `"FFF,FFF"` causes the modem firmware to withhold QRTR node 3 — always keep the stock `lgeimg.mbn`.
  - Proprietary LG DMI QMI service identified from stock `libvss_dmi_qcci.so`: **Service ID `702` (`0x2be`), version `2`, instance `1`** (`msg_id 0x0600` 267 B req/resp; `0x0601` 7 B req / 1041 B resp / 1034 B ind).
  - Real `IMEI`/`MEID`/`ESN` are retained when `efs{1,2,3}.bin` match the device's stock backup after a cold boot.

## 5. DisplayPort / HDMI, Audio & Wacom AES Stylus
- `&usb_1_qmpphy` uses `orientation-switch;`; `dp_panel.c` caps `max_supported_bpp = 24`.
- Stereo speakers (`tfa987x.c`, 10 V boost from `tfa98xx.cnt`), Quad DAC (`es9218p.c`, 24-bit/192 kHz, `ESS_0103`), WCD9385 headset/ASMR `Mic2`, HDMI/DP audio (`mm5-dai-link`), and PipeWire/WirePlumber Hi-Res profiles.
- Stylus Wacom AES (`lg-sw42902.c`): `BTN_TOOL_PEN`, pressure `0..4095`, tilt `ABS_TILT_X/Y`, `enable_irq_wake` on suspend/resume.

## 6. Cameras (`S5KGW1` / `S5K3M5` / `S5K3J1`) & SLPI Sensors
- All 3 cameras operate via `camss` + `libcamera` SoftISP (`FD650`) with factory CCMs (`userspace/libcamera/ipa/simple/*.yaml`).
- `v60-camera.py` uses `libcamerasrc` (`1280×720`) for preview and Venus H.264 MP4 recording.
- Both VCMs (`21-0072` `lc898219xi`, `23-000c` `dw9800`) suspend cleanly under runtime PM (`vreg_cam_rear_n_afvdd` and `vdd_hap_boost` disabled when idle).
- `AutoSuspendIdleTimeoutSec=0` remains set in `powerdevilrc` while deep `s2idle` blockers (`shutdown_lock`, `sleep_lock`, `qcom_geni_serial_uart1`) are profiled (`[FUERTE-04]`).
