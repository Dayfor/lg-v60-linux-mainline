# Master Index — LG V60 ThinQ (`timelm`)

Quick subsystem lookup table. Each entry maps files **inside this repository** to their **target paths** in the kernel tree or on Mobian.

---

## 1. Charging, USB-C PD, Qi Wireless & Fuel Gauge (`PM8150B` / `IDT P9222`)
- **Kernel:** `kernel/drivers/power/supply/idtp9222_charger.c`, `kernel/patches/0001-lge-timelm-sm8250-mainline.patch` (`qcom_pm8150b_charger.c`, `qcom_fg.c`, `qcom_pmic_typec_pdphy.c`), `kernel/dts/sm8250-lge-timelm.dts`
- **Userspace:** `userspace/bin/v60-thermal-manager.sh` → `/usr/local/bin/v60-thermal-manager.sh` (USB+Qi mutual exclusion, thermal pause `>= 46 °C`, `charge_control_end_threshold` aware)
- **Notes:** `docs/HARDWARE_NOTES.md` (Section 2), `docs/diagnostics/diagnostico_carga.txt`

## 2. Power, CPU/GPU/DDR Performance & Thermals
- **DTS / Kernel:** `llcc_bwmon` (`pmu@9091000`), `cpu_bwmon` (`pmu@90b6400`), real Adreno 650 ACD (`qcom,opp-acd-level` + `aoss_qmp`), `governor_msm_adreno_tz.c`, `pm8150b-thermal` (`cdevs=30`) & `skin-thermal` (`cdevs=60`)
- **Userspace:**
  - `userspace/sbin/v60-power-tune`, `userspace/systemd/system/v60-power-tune.service`
  - `userspace/systemd/system/{v60-thermal-manager.service,v60-cpu-efficiency.service}`
  - `userspace/bin/v60-perf` → `/usr/local/bin/v60-perf` (`305–587 MHz` / `performance` / `turbo`)
  - `userspace/sudoers/v60-perf` → `/etc/sudoers.d/v60-perf`
  - `userspace/sbin/v60-power-profile`, `userspace/udev/80-v60-power-profile.rules`

## 3. OLED Panel (`sw43103`), Touch/Stylus (`sw42902`) & USB-C DisplayPort / HDMI
- **Kernel:** `kernel/drivers/gpu/drm/panel/panel-lg-sw43103.c`, `kernel/drivers/input/touchscreen/lg-sw42902.c`, `dsi_host.c` & `clk.c` fixes in `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
- **Userspace:**
  - `userspace/bin/v60-display-ctl.py` + `userspace/applications/system/v60-display-ctl.desktop` (GUI DP 1.4 HBR3 control app)
  - `userspace/bin/{v60-hdmi-dock,v60-dp-mode,v60-scale}`
  - `userspace/systemd/user/v60-hdmi-dock.service`, `userspace/udev/80-v60-backlight.rules`
  - `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/`

## 4. Audio, Stereo Speakers (`TFA987x`), Quad DAC (`ES9218P`) & 3.5 mm Jack
- **Kernel:** `kernel/drivers/sound/soc/codecs/{es9218p.c,es9218p.h}`, `tfa987x.c`, `sm8250.c`, `q6dsp-lpass-ports.c`
- **PipeWire / WirePlumber:** `userspace/pipewire/pipewire.conf.d/{50-v60-audio-hires.conf,51-v60-speaker-dsp.conf}`, `userspace/wireplumber/wireplumber.conf.d/52-v60-audio-hires.conf`
- **ALSA UCM2:** `userspace/alsa-ucm2/LG/timelm/{timelm.conf,HiFi.conf,HDMI.conf,VoiceCall.conf}`, `userspace/alsa-ucm2/conf.d/sm8250/LG V60 ThinQ.conf`
- **CLI & Jack switch:** `userspace/bin/{v60-audio-ctl,v60-jack-switch}`, `userspace/systemd/user/v60-jack-switch.service`, `userspace/udev/72-v60-jack.rules`

## 5. Auto-Rotation, SLPI Sensors & `hexagonrpc`
- **Patch:** `hexagonrpc/{BASE_COMMIT.txt,0001-v60-virt-dir-readdir.patch,cross-arm64.txt}`
- **Services & Rules:** `hexagonrpcd.service`, `iio-sensor-proxy.service.d/override.conf`, `v60-sensor-kick`, `v60-gyro-uinput`, `50-v60-sensor-proxy.rules`, `81-v60-ssc-sensors.rules`

## 6. Wi-Fi (`ath11k`), Bluetooth (`QCA6390`), NFC (`NXP NCI`), FM Radio & SDX55M 5G Modem
- **NetworkManager & udev:** `10-v60-usb.conf`, `80-v60-wifi-powersave.conf`, `60-v60-pcie-pm.rules`, `60-v60-bt-stability.rules`, `99-qca6390-bt-nosuspend.rules`
- **NFC & FM:** `nfc@28` (`nxp,nxp-nci-i2c` → `/sys/class/nfc/nfc0`), `kernel/drivers/media/radio/rtc6226/`
- **SDX55M 5G Modem:** `docs/MODEM_SDX55M.md`, `v60-modem-setup`, `v60-modem-rfs-sync`, `v60-sdx55-rfsd`, `v60-sdx55-efssave`, `v60-sim-hotplug`, `78-v60-sdx55m-mm.rules`, `79-v60-sdx55-efssave.rules`, `sdx55m.conf`
- **Haptics:** `kernel/drivers/input/misc/{dw7800-haptics.c,qcom-spmi-haptics.c}`, `haptics.conf`, `72-v60-haptics.rules`

## 7. Cameras, VCMs, OIS & `camss` (`S5KGW1` / `S5K3M5` / `S5K3J1`)
- **Kernel:** `kernel/drivers/media/i2c/{s5kgw1.c,s5kgw1_ois_fw.h,s5k3j1.c}`, `lc898217xc.c`, `dw9807-vcm.c`, `camss-csiphy.c`
- **Calibration & WirePlumber:** `userspace/libcamera/ipa/simple/{s5kgw1.yaml,s5k3m5.yaml,s5k3j1.yaml}`, `userspace/wireplumber/wireplumber.conf.d/51-v60-cameras.conf`

## 8. UFS Storage, Initramfs, Build & Verification Scripts
- **UFS & sysctl:** `userspace/sysctl.d/99-v60-flush.conf`, `pinctrl-msm.c` & `ufs-qcom.c` (`UFS_RESET` pinctrl)
- **Initramfs:** `initramfs/{init,pack-initramfs.sh,build-initramfs.sh}` (includes version-agnostic usrmerge self-heal)
- **Scripts:**
  - `scripts/{apply-kernel-patches.sh,build-bootimg.sh,make-vbmeta-dtbo.sh,build-rom-release.sh,flash-rom.sh}`
  - `scripts/{extract-stock-firmware.sh,link-drivers.sh,install-userspace.sh,setup-v60.sh}`
  - `scripts/{integrate-first-boot-rootfs.sh,prepare-release-v3-rootfs.sh,build-debs.sh,v60-repair-live.sh,v60-verify-live.sh}`
  - `scripts/{install-v60-apps.sh,install-v60-steamdeck.sh,install-v60-fsr-hub.sh}`

## 9. First-Boot Setup Wizard & Optional Apps
- **GUI Setup Wizard (6-page PyQt6):** `userspace/bin/v60-first-boot-wizard.py`, `userspace/applications/system/v60-first-boot.desktop`
- **Shared libs:** `userspace/lib/python/{v60_i18n.py,v60_hub_common.py,v60_phoc_common.py}`
- **Apps:** `v60-telemetry.py`, `v60-camera.py`, `v60-nav-config.py`, `v60-nav-backd.py`, `v60-app-manager.py`, `v60-mouse-config.py`, `mouse_touch.py`, `v60-float-hub.py`, `v60-float-hubd.py`, `v60-mouse-close-pill`
- **Gaming:** `userspace/steamdeck/*`, `userspace/turnip-v819/*`, `userspace/gaming/*`, `userspace/profile.d/{turnip-gaming.sh,xbox-sdl2.sh}`
- **Documentation:** `README.md`, `CREDITS.md`, `docs/{INSTALL_GUIDE.md,HARDWARE_NOTES.md,MODEM_SDX55M.md,FINGERPRINT_ET713.md,CAMERA_ADVANCED.md,DUAL_SCREEN.md,OPTIONAL_APPS.md,FIRMWARE_MANIFEST.txt}`
