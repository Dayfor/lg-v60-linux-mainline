# Credits, Sources, and Attributions

This project integrates, adapts, and builds upon the work of multiple open-source projects and mobile Linux communities. We explicitly credit and thank the original authors and projects:

## 1. Linux Mainline Kernel & Qualcomm SM8250
- **The Linux Kernel & Qualcomm/Linaro Mainline Contributors** (GPL-2.0): `msm` DRM/Freedreno, `qcom-camss`, `q6dsp`/`ASoC`, `mhi`/`mhi-sahara`, `ath11k`, `qcom-spmi`, `ufs-qcom`, and base Snapdragon 865 (`sm8250`) support.
- **omnipha — `linux-qualcomm-sm8250`** (<https://github.com/omnipha/linux-qualcomm-sm8250>, base commit `ca4cf2a27f8b83ac58292521d30d7b215a1e04f5`): Linux 7.2 SM8250 kernel tree upon which `timelm` patches are applied.
- **LG Electronics Open Source Release (GPL-2.0)** — official stock kernel source for the **LG V60 ThinQ 5G (`LM-V600TM` / `timelm` / `kona`)**: used as technical reference and GPLv2 base for porting and validating hardware-specific drivers and parameters on Linux 7.2 Mainline:
  - `es9218p` (ESS Sabre Quad DAC ES9218P / ES9219C)
  - `radio-rtc6226` (Richwave RTC6226 FM tuner)
  - `lg-sw42902` (touchscreen and Wacom AES active stylus)
  - `panel-lg-sw43103` (1080×2460 DSC OLED panel)
  - `dw7800-haptics` (Dongwoon DW7800 linear actuator)
  - `idtp9222_charger` (IDT P9222 Qi wireless power receiver)
  - `qpnp-pdphy` & `smb5` / `qpnp-fg-gen4` parameter references (USB-C PD `SIG_TX_IRQ`, current limits, JEITA, charging watchdog, and `qcom,opp-acd-level`)
  - Register/mode sequences and OIS initialization (`lc898124ep3`) for Samsung `s5kgw1`, `s5k3m5`, and `s5k3j1` sensors, plus Device Tree tables and ALSA calibration.

## 2. Base OS, Desktop Environment & Mobile Linux Middleware
- **Mobian Project & Debian Project** (<https://mobian.org/>, <https://www.debian.org/>): `arm64` base distribution, packaging infrastructure, and mobile support.
- **KDE & Plasma Mobile 6** (<https://plasma-mobile.org/>): `kwin_wayland` compositor, mobile shell, `plasma-nm`, `plasma-keyboard`, and `kscreen-doctor`.
- **linux-msm** (<https://github.com/linux-msm>):
  - **`hexagonrpc` / `hexagonrpcd`** (base commit `3702396f3ef64a9e56af3aabc4d926f7007dd7ea`) for the SLPI sensor bridge.
  - **`pd-mapper`**, **`qrtr`**, and Qualcomm DSP/modem integration utilities.
- **freedesktop.org / `iio-sensor-proxy` & `libssc`**: Qualcomm SSC/SLPI sensor support and native rotation.
- **PipeWire, WirePlumber & ALSA Project (UCM2)** (<https://pipewire.org/>): Hi-Res audio routing, speaker DSP filters, and automatic Bluetooth/USB/3.5mm/HDMI switching.
- **libcamera** (<https://libcamera.org/>): `simple` pipeline and Software ISP (`ipa_softisp` GPU/CPU) for all 3 camera sensors.
- **ModemManager & `libqmi` / `libmbim`**: Qualcomm SDX55M 5G modem management over QRTR/MHI.

## 3. Vulkan Graphics & Optional ARM64 Gaming Stack
- **Mesa 3D / Freedreno & Turnip Team** (<https://mesa3d.org/>): open-source **Turnip** Vulkan driver for Qualcomm Adreno 650 (`a6xx_gen3`) and Zink.
- **Mesa Turnip Community (v819 profile)**: reference `UpdateAfterBind` descriptor settings and `a6xx_gen3` parameters adapted to mainline Mesa in [`userspace/turnip-v819/`](userspace/turnip-v819/).
- **Valve Steam ARM64 / Gamescope / Proton-CachyOS**: gaming environment integrated via [`scripts/install-v60-steamdeck.sh`](scripts/install-v60-steamdeck.sh) and [`scripts/install-v60-fsr-hub.sh`](scripts/install-v60-fsr-hub.sh).
- **FEX-Emu** (<https://fex-emu.com/>), **Box64** (ptitSeb, <https://github.com/ptitSeb/box64>), **Proton / CachyOS Proton**, **DXVK**, **VKD3D-Proton**, **MangoHud**, and **Waydroid**.

## 4. Boot, Initramfs & Tooling
- **BusyBox**, **Android `mkbootimg` / `avbtool`**, and **TWRP**.

---

## Proprietary Blobs & License Notice
- This repository **does not distribute** proprietary Qualcomm/LG firmware or personal device data (`IMEI`, `EFS`, `persist`, serial numbers, or accounts). The helper scripts (`extract-stock-firmware.sh`, `link-drivers.sh`) extract required blobs locally in **read-only mode** from the user's own factory partitions.
- All kernel code and derived patches retain their original **GPL-2.0** license.
- If any attribution or link is missing, please open an issue or pull request and it will be added promptly.
