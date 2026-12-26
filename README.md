# LG V60 ThinQ 5G (`LM-V600TM` / `timelm`) — Linux Mainline & Mobian / Plasma Mobile 6

Port and hardware bring-up of **Linux 7.2 Mainline** (`omnipha/linux-qualcomm-sm8250`) and **Mobian (Debian forky) + Plasma Mobile 6 (KWin Wayland)** for the **LG V60 ThinQ 5G (Snapdragon 865 / SM8250)**.

- **Full step-by-step guide (ROM-style & build-from-source):** [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md)
- **Master subsystem index:** [`docs/INDEX.md`](docs/INDEX.md)
- **Optional modules & apps (`install-v60-apps.sh`):** [`docs/OPTIONAL_APPS.md`](docs/OPTIONAL_APPS.md)
- **Credits & open-source attributions:** [`CREDITS.md`](CREDITS.md)

> **About GitHub and firmware:** This Git repository stores only source code, patches, scripts, and configurations (no large `.img` files, no proprietary blobs, and no personal data). The base install (`scripts/install-userspace.sh --core-only`) provides a clean **Mobian + Plasma Mobile 6** system with V60 hardware support, while the **6-page graphical First-Boot Setup Wizard** (`v60-first-boot-wizard.py`) lets users extract firmware, link drivers, configure system/battery/firewall settings, and install or uninstall optional apps without touching a terminal. Large release images are built with `scripts/build-rom-release.sh` for **GitHub Releases**, and the required blob list is documented in [`docs/FIRMWARE_MANIFEST.txt`](docs/FIRMWARE_MANIFEST.txt) (extracted read-only from your own stock **Android 11, 12, or 13** `LM-V600TM` slot or clean KDZ).

---

## Quick ROM-Style Install (GitHub Releases + `fastboot`)

With an unlocked LG V60 bootloader and the release files downloaded to `./release`:

```bash
./scripts/flash-rom.sh --release-dir ./release --slot b --flash-userdata
```

This verifies `SHA256SUMS.txt`, flashes `vbmeta_b`, `dtbo_b`, `boot_b`, `recovery_b` (if `recovery.img` is present), and `rootfs.img` to `userdata` (`/dev/sda28`), sets slot `b` active, and reboots. On first login into Plasma Mobile 6, the **V60 Setup Wizard** launches automatically. See [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md) for details.

---

## Hardware Status

| Subsystem | Driver / Implementation | Status |
|---|---|---|
| SoC & Internal Storage (UFS) | `ufshcd`, `ufs-qcom` (official `pinctrl` `UFS_RESET`, native `write back` + balanced `sysctl`) | Working (root on UFS `/dev/sda28`) |
| OLED Display (`sw43103` 1080×2460) | `panel-lg-sw43103.c` (DSI CMD), `dsi_host.c` & `clk.c` orphan-reparent fixes | Working with backlight control (`tainted=0`) |
| Touchscreen (`sw42902`) & Wacom AES Stylus | `lg-sw42902.c` (`BTN_TOOL_PEN`, 4096 pressure levels, tilt, `dev_pm_ops` + `enable_irq_wake`) | Working (touch + AES pen + wakeup) |
| Wi-Fi, Bluetooth, NFC & FM Radio | `ath11k_pci` + `qca6390` + `bluez` (`BT_LE`, `BT_RFCOMM`, `BT_BNEP`, `wifi.powersave = 2`, `iw power_save off`, PCIe `on`) + `v60-fix-plasma-wifi` + `nxp-nci-i2c` (`@0x28` on `&i2c1`, `/sys/class/nfc/nfc0`) + `radio-rtc6226` (`@0x64` on `&i2c15`) | Working (BT audio HFP/BLE + stable Wi-Fi + NFC + FM V4L2 module) |
| USB-C PD Charging & Fuel Gauge | `qcom_pm8150b_charger.c` (`FLOAT_VOLTAGE_CFG` 4.45 V, hardware JEITA `0x90`, 384-min safety timer `0xA2`, charging watchdog on plugin, `charge_control_end_threshold`, 5V–9V `sink-pdos`) + `qcom_pmic_typec_pdphy.c` (`SIG_TX_IRQ` completion fix) + `qcom_fg.c` (Coulomb counter `∫ I dt` over 5000 mAh + OCV anchor + `Charging` hysteresis) + `v60-thermal-manager.sh` | Working (accurate non-jumping %, stable USB-C, thermal protection) |
| Qi Wireless Charging (`IDT P9222`) | `idtp9222_charger.c` (`&i2c4` `@0x61`, BPP/EPP 9V `REG_ADDR_VOUT` + FOD, USB+Qi mutual exclusion in `v60-thermal-manager.sh`) | Supported in kernel/DTS (`power_supply/wireless`) |
| Hall Switches / Dual Screen Cover | `gpio-keys-cover` (`SW_LID` GPIO 126, `SW_TABLET_MODE` GPIO 134, `SW_DOCK` GPIO 121) | Supported in DTS |
| Rear Ultra-Wide Camera (`s5k3m5`) | `samsung,s5k3m5` on `&cci0_i2c1` + `camss` + `libcamera` SoftISP (`FD650` + factory CCM `s5k3m5.yaml`) | Working (`4208×3120` @ 30 fps via `cam` / `libcamera`) |
| Rear Main Camera 64/16 MP (`s5kgw1`) | `s5kgw1.c` + `s5kgw1_ois_fw.h` (`@0x3d`, C-PHY 3-trio `1.248 Gbps`, 3 modes @ 30 fps base) + VCM `lc898219xi` + **OIS `lc898124ep3` (`@0x3e`)** + Flash V4L2 + `s5kgw1.yaml` | Working (AF/OIS/Flash + CCM + default in PipeWire) |
| Front Camera 10 MP (`s5k3j1`) | `s5k3j1.c` (`@0x2d`, D-PHY 4-lane `905.6 Mbps`, `3648×2736@30` & `3648×2052@30`, `rotation = <90>`) + VCM `dw9800` + `s5k3j1.yaml` | Working (orientation + AF + CCM + Venus H.264 MP4) |
| USB-C DisplayPort / HDMI | `qcom-qmp-combo-phy` (`orientation-switch`) + `dp_panel.c` (24 bpp max) + `v60-hdmi-dock` + `v60-display-ctl.py` | Working (`1920×1080@60Hz` / 4K30 / DP 1.4 HBR3) |
| Stereo Speakers, 3.5 mm Jack & DP Audio | `tfa987x.c` (10 V boost `tfa98xx.cnt` + 24-bit TDM) + `es9218p.c` (24-bit/192 kHz, `ESS_0103`) + `q6dsp-lpass-ports.c`/`sm8250.c` + PipeWire/WirePlumber + ALSA UCM2 (`LG/timelm`, `VoiceCall`, `Mic2` ASMR) + `v60-audio-ctl` | Working (10 V DSP speakers, Quad DAC Hi-Res, DP audio, headset mic, ASMR) |
| Haptics | `dw7800-haptics.c` + `qcom-spmi-haptics.c` | Working |
| Auto-Rotation, Gyro & SLPI | `hexagonrpcd` (`0001-v60-virt-dir-readdir.patch` + factory `sns` registry) + `iio-sensor-proxy` + `v60-sensor-kick` + native KWin/Plasma Mobile rotation + `v60-gyro-uinput` | Working |
| Power, CPU, GPU & PMIC Thermals | `governor_msm_adreno_tz.c` (8 OPPs + real Adreno 650 ACD via `aoss_qmp`) + `llcc_bwmon` + `cpu_bwmon` + `SCHED_CLUSTER`/`UCLAMP`/`MGLRU`/`TEO`/`TCP_BBR`/`NTSYNC`/`HZ_300` + `pm8150b-thermal` (`cdevs=30`) + `skin-thermal` (`cdevs=60`) | Working (dynamic 150–800 MHz scaling, `tainted=0`) |
| SDX55M 5G Modem & Gaming Peripherals | `rmtfs_mem` + `v60-sdx55-rfsd` + `v60-sdx55-efssave` + built-in PS4/PS5/Nintendo/Xbox FF drivers + `exFAT`/`NTFS3` | SIM detected (ICCID/IMSI/IMEI OK); VoLTE/IMS & QMI 702 SIM-unlock in progress |

---

## Building from Source

### 1. Linux Kernel (`Image.gz`, `dtbs`, modules)
```bash
git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
cd linux-qualcomm-sm8250
git checkout ca4cf2a27f8b83ac58292521d30d7b215a1e04f5

../lg-v60-linux-mainline/scripts/apply-kernel-patches.sh .
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs modules
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- INSTALL_MOD_PATH=/path/to/rootfs modules_install
```

### 2. SLPI Sensor Daemon (`hexagonrpcd`)
```bash
git clone https://github.com/linux-msm/hexagonrpc.git
cd hexagonrpc
git checkout 3702396f3ef64a9e56af3aabc4d926f7007dd7ea
git apply ../lg-v60-linux-mainline/hexagonrpc/0001-v60-virt-dir-readdir.patch
meson setup build-arm64 --cross-file ../lg-v60-linux-mainline/hexagonrpc/cross-arm64.txt
ninja -C build-arm64
```

### 3. `initramfs` & Full Release Package
```bash
./initramfs/build-initramfs.sh /path/to/busybox-arm64 initramfs.cpio.gz

./scripts/build-rom-release.sh \
  --kernel ../linux-qualcomm-sm8250/arch/arm64/boot/Image.gz \
  --dtb ../linux-qualcomm-sm8250/arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dtb \
  --initramfs ./initramfs.cpio.gz \
  --raw-rootfs /path/to/rootfs.raw.img \
  --shrink-rootfs \
  --out-dir ./release-out
```
*(To integrate the 6-page First-Boot Wizard into a clean Mobian image, run `sudo ./scripts/integrate-first-boot-rootfs.sh release-out/mobian-v60-timelm-rootfs.img`.)*

### 4. Post-Flash Verification
```bash
./scripts/v60-verify-live.sh                # run on the phone
./scripts/v60-verify-live.sh mobian@<ip>    # or remotely over SSH
```

---

## Optional Modules & Apps (`install-v60-apps.sh`)

You can install or uninstall any optional utility individually, by pack, or graphically from **V60 Setup Wizard** (`v60-first-boot-wizard.py --force`):

```bash
./scripts/install-v60-apps.sh --list                     # list modules & status
sudo ./scripts/install-v60-apps.sh                       # interactive menu (install/remove all or one-by-one)
sudo ./scripts/install-v60-apps.sh --pack apps           # install all 6 core V60 GUI apps
sudo ./scripts/install-v60-apps.sh mouse float-hub       # install specific modules
sudo ./scripts/install-v60-apps.sh gaming es-keyboard    # optional gaming + Spanish keyboard
sudo ./scripts/install-v60-apps.sh --remove float-hub    # cleanly uninstall any module
```

See [`docs/OPTIONAL_APPS.md`](docs/OPTIONAL_APPS.md) for the full catalog. All GUI apps, `.desktop` entries, and QuickSettings automatically follow the system language (`es` / `en`) via `v60_i18n.py`.

---

## Credits & Attributions

Built on **Linux Mainline**, **omnipha (`linux-qualcomm-sm8250`)**, GPLv2 source code from **LG Electronics (`LM-V600TM`)**, **Mobian / Debian**, **KDE Plasma Mobile 6**, **linux-msm (`hexagonrpc`, `pd-mapper`, `qrtr`)**, **libcamera**, **PipeWire / WirePlumber / ALSA UCM2**, **Mesa Freedreno / Turnip**, **Valve Steam ARM64 / Gamescope**, **FEX-Emu**, **Box64**, **DXVK / VKD3D-Proton / CachyOS Proton**, **MangoHud**, and **Waydroid**.

See **[`CREDITS.md`](CREDITS.md)** for full attributions, licenses, and proprietary blob notices.
