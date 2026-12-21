# Índice maestro del proyecto LG V60 ThinQ (`timelm`)

Guía de búsqueda rápida por subsistema. Cada sección indica los archivos exactos **dentro de este repositorio** y su **ruta destino** en el árbol del kernel o en el teléfono (Mobian).

---

## 1. Carga, batería USB-PD, carga inalámbrica Qi y Fuel Gauge (`PM8150B` / `IDT P9222`)
- **Parches del kernel (`drivers/power/supply/qcom_pm8150b_charger.c`, `qcom_fg.c`, `idtp9222_charger.c`):**
  - Repo: `kernel/drivers/power/supply/idtp9222_charger.c`, `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`, `kernel/dts/sm8250-lge-timelm.dts`
  - Qué resuelve: rango continuo `5V–12V` (`0x0c`), modo `SW_OVERRIDE_HC_MODE` (`CMD_ICL_OVERRIDE = 0`) para superar 500 mA, lectura de contratos `tcpm-source-psy-*` (`USB-PD`), desbloqueo `DCIN` (`0x440`), receptor inalámbrico Qi `IDT P9222` en `&i2c4` (`power_supply/wireless`), exposición de `CHARGE_FULL`/`CHARGE_NOW`/`ENERGY_FULL_DESIGN` para `upower` y switches Hall Dual Screen (`SW_LID`, `SW_TABLET_MODE`, `SW_DOCK`).
- **Protección térmica de carga y rendimiento en userspace:**
  - Repo: `userspace/bin/v60-thermal-manager.sh` → Sistema: `/usr/local/bin/v60-thermal-manager.sh`
  - Respeta la negociación USB-C TCPM (sin forzar 2.2 A hacia arriba), limita la corriente de carga por temperatura de batería (`>= 38°C / >= 41°C / >= 45°C`) y aplica escalado térmico de CPU para `SOC`, batería y `skin-thermal` (apoyado por `cooling-maps` pasivos/activos en `kernel/dts/sm8250-lge-timelm.dts`).
- **Notas y diagnóstico histórico:**
  - `docs/HARDWARE_NOTES.md` (sección 2)
  - `docs/diagnostics/diagnostico_carga.txt`

## 2. Consumo de energía, rendimiento bruto CPU/GPU/DDR y estabilidad térmica
- **Hardware BWMON y tablas OPP/Interconnect en DTS (`kernel/dts/sm8250-lge-timelm.dts`):**
  - `llcc_bwmon: pmu@9091000` (`qcom,sc7280-llcc-bwmon`, 12 pasos hasta `10437000 kBps` / 2736 MHz LPDDR5) y `cpu_bwmon: pmu@90b6400` (`qcom,sdm845-bwmon`, 7 pasos hasta `15258000 kBps` / 1000 MHz LLCC).
  - `&cpu4_opp17`/`18` y `&cpu7_opp17`..`20` con voto `opp-peak-kBps = <10437000 51609600>`, más `&gpu` con `interconnect-names = "gfx-mem"` y OPPs estables con voltaje RPMh (`587 MHz NOM`, `670 MHz NOM_L1`, `750 MHz NOM_L2`, `800 MHz TURBO`).
- **Control de energía, perfiles y guardia anti-UVLO:**
  - Repo: `userspace/sbin/v60-power-tune` → Sistema: `/usr/local/sbin/v60-power-tune`
  - Repo: `userspace/systemd/system/v60-power-tune.service` → Sistema: `/etc/systemd/system/v60-power-tune.service`
  - Repo: `userspace/systemd/system/v60-thermal-manager.service` → Sistema: `/etc/systemd/system/v60-thermal-manager.service`
  - Repo: `userspace/systemd/system/v60-cpu-efficiency.service` → Sistema: `/etc/systemd/system/v60-cpu-efficiency.service` (`schedutil` `rate_limit_us = 1000`)
  - Repo: `userspace/bin/v60-perf` → Sistema: `/usr/local/bin/v60-perf` (`powersave`, `balanced` = stock completo `1.80/2.42/2.84 GHz` + GPU `587 MHz`, `performance` = `670 MHz`, `turbo` = `800 MHz`)
  - Repo: `userspace/sudoers/v60-perf` → Sistema: `/etc/sudoers.d/v60-perf`
  - Qué resuelve: restaura el rendimiento bruto completo Snapdragon 865/865+ sin throttling artificial en `balanced`, mantiene Wi-Fi (`iw power_save off`) y PCIe (`0000:*` y `0002:*`) en `on`, y aplica guardia anti-UVLO (`< 25%` o `< 3.55 V` descarga → GPU `587 MHz`).
- **DTS experimental OC 870 MHz (referencia no activa por defecto):**
  - Repo: `kernel/dts/experimental/timelm_oc_870mhz.dts` (ver `docs/diagnostics/diagnostico_reinicio_steam.txt` sobre riesgo UVLO con batería baja).

## 3. Pantalla OLED (`sw43103`), táctil (`sw42902`) y salida USB-C HDMI/DP
- **Drivers nuevos y parches DRM/PHY/DP:**
  - Repo: `kernel/drivers/gpu/drm/panel/panel-lg-sw43103.c` → Kernel: `drivers/gpu/drm/panel/`
  - Repo: `kernel/drivers/input/touchscreen/lg-sw42902.c` → Kernel: `drivers/input/touchscreen/`
  - Parche DP/PHY en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`: `dp_panel.c` (`max_supported_bpp = 24`), `phy-qcom-qmp-combo.c` (`pipe_clk`), `sm8250-lge-timelm.dts` (`orientation-switch;`).
- **Control seguro de HDMI / DisplayPort, app gráfica y brillo OLED:**
  - Repo: `userspace/bin/v60-display-ctl.py` → `/usr/local/bin/v60-display-ctl.py` + `userspace/applications/system/v60-display-ctl.desktop` → `/usr/local/share/applications/v60-display-ctl.desktop` (app gráfica PyQt6 sin terminal: presets DP 1.4 HBR3 hasta `4K@60Hz`, modos Escritorio PC / Espejo / Extendido / Solo Móvil, escala, rotación, audio HDMI y apagado seguro del OLED)
  - Repo: `userspace/bin/v60-hdmi-dock`, `userspace/bin/v60-dp-mode`, `userspace/bin/v60-scale` → `/usr/local/bin/`
  - Repo: `userspace/systemd/user/v60-hdmi-dock.service` → `~/.config/systemd/user/`
  - Repo: `userspace/udev/80-v60-backlight.rules` → `/etc/udev/rules.d/`
  - Reglas DP/USB hub opcionales: `userspace/udev/optional/{60-v60-dp-power.rules,60-v60-usb-hub-power.rules}` (instaladas solo con módulo `autorotate-dock`).
  - QuickSetting escala: `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/` → `/usr/share/plasma/quicksettings/`

## 4. Audio, Altavoces estéreo (`TFA987x`), Quad DAC (`ES9218P`) y Jack 3.5 mm
- **Drivers y parches ASoC:**
  - Repo: `kernel/drivers/sound/soc/codecs/es9218p.c`, `es9218p.h` → Kernel: `sound/soc/codecs/` (24-bit por defecto, sample-rate sync en `bypass2hifi`, cambio en vivo `HEADSET TYPE 1/2/3`, kcontrols `*_HARMONIC_*` `0..255` sin `-EPERM`, calibración `ESS_0103`)
  - `tfa987x.c` (boost 10V `0x78` `tfa98xx.cnt` + TDM 24-bit + kcontrols `Boost Switch`/`Speaker Gain`/`Amp Gain`), `sm8250.c` (24-bit `PRI_MI2S`, Hi-Res pass-through + BCLK dinámico `TERT_MI2S`), `q6dsp-lpass-ports.c` (`TERT_MI2S_RX` 44.1–192 kHz / `S24_LE`), `tfa987x Kconfig/Makefile` en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
- **PipeWire Hi-Res, Speaker DSP y CLI de control:**
  - Repo: `userspace/pipewire/pipewire.conf.d/{50-v60-audio-hires.conf,51-v60-speaker-dsp.conf}` → `/etc/pipewire/pipewire.conf.d/` (`44.1–192 kHz`, filtro EQ/protección `aisound_tune` exclusivo para altavoces internos)
  - Repo: `userspace/wireplumber/wireplumber.conf.d/52-v60-audio-hires.conf` → `/etc/wireplumber/wireplumber.conf.d/` (`S24LE` + `disable-batch`)
  - Repo: `userspace/bin/v60-audio-ctl` → `/usr/local/bin/v60-audio-ctl`
- **Perfil ALSA UCM2:**
  - Repo: `userspace/alsa-ucm2/LG/timelm/{timelm.conf,HiFi.conf,HDMI.conf,VoiceCall.conf}` → `/usr/share/alsa/ucm2/LG/timelm/` (incluye `Speaker` con boost 10V, `Headphones` con compander WCD `LOHIFI`, `Headphones2` Quad DAC, `HDMI`, `VoiceCall`, `Headset` y `Mic2` ASMR `AMIC1+AMIC5` stock)
  - Repo (symlink): `userspace/alsa-ucm2/conf.d/sm8250/LG V60 ThinQ.conf` → `/usr/share/alsa/ucm2/conf.d/sm8250/LG V60 ThinQ.conf`
- **Conmutador de jack 3.5 mm:**
  - Repo: `userspace/bin/v60-jack-switch` → `/usr/local/bin/`
  - Repo: `userspace/systemd/user/v60-jack-switch.service` → `~/.config/systemd/user/`
  - Repo: `userspace/udev/72-v60-jack.rules` → `/etc/udev/rules.d/`

## 5. Rotación automática, Sensores SLPI y `hexagonrpc`
- **Parche de directorio virtual para SLPI (`hexagonrpcd`):**
  - Repo: `hexagonrpc/BASE_COMMIT.txt`, `hexagonrpc/0001-v60-virt-dir-readdir.patch`, `hexagonrpc/cross-arm64.txt`
- **Servicio `hexagonrpcd`, orden de arranque de sensores y Polkit:**
  - Repo: `userspace/systemd/system/hexagonrpcd.service`, `hexagonrpcd.service.d/override.conf` → `/etc/systemd/system/`
  - Repo: `userspace/systemd/system/iio-sensor-proxy.service.d/override.conf` → `/etc/systemd/system/iio-sensor-proxy.service.d/`
  - Repo: `userspace/sbin/v60-sensor-kick`, `userspace/systemd/system/v60-sensor-kick.service` → `/usr/local/sbin/` y `/etc/systemd/system/` (`Type=simple`, verifica `HasAccelerometer = b true` sin reiniciar sensores sanos en arranque)
  - Repo: `userspace/polkit/50-v60-sensor-proxy.rules` → `/etc/polkit-1/rules.d/`
  - Repo: `userspace/udev/81-v60-ssc-sensors.rules` → `/etc/udev/rules.d/`
- **Rotación de pantalla:**
  - Gestionada nativamente por **KWin / Plasma Mobile 6** vía `iio-sensor-proxy` (`libssc` / SLPI), sin demonio externo `v60-autorotate`.

## 6. Wi-Fi (`ath11k`), Bluetooth (`QCA6390`), NFC (`NXP NCI`), USB y Módem 5G (`SDX55M`)
- **Wi-Fi / Bluetooth / NFC / PCIe / USB:**
  - Kernel config: `kernel/config/timelm_defconfig` (`CONFIG_BT_LE=y`, `CONFIG_BT_RFCOMM=m`, `CONFIG_BT_BNEP=m`, `CONFIG_BT_AOSPEXT=y`, `CONFIG_BT_MSFTEXT=y`).
  - Repo: `userspace/networkmanager/10-v60-usb.conf`, `80-v60-wifi-powersave.conf` (`wifi.powersave = 2`) → `/etc/NetworkManager/conf.d/` (`install-userspace.sh` desactiva `systemd-networkd` redundante).
  - Repo: `userspace/udev/{60-v60-pcie-pm.rules,60-v60-bt-stability.rules,99-qca6390-bt-nosuspend.rules}` → `/etc/udev/rules.d/`
  - NFC (`nfc0`): `kernel/dts/sm8250-lge-timelm.dts` (`&i2c1` `nfc@28` `nxp,nxp-nci-i2c`, módulos `nfc`/`nci`/`nxp_nci`).
  - Radio FM V4L2 (`rtc6226`): `kernel/drivers/media/radio/rtc6226/{Makefile,radio-rtc6226.h,radio-rtc6226-common.c,radio-rtc6226-i2c.c}` (`&i2c15` `fm-radio@64`, `CONFIG_RADIO_RTC6226=m`).
- **Módem 5G (`SDX55M`):**
  - Parches `mhi/host/sahara.c` y DTS en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
  - Repo: `userspace/bin/v60-modem-setup`, `userspace/systemd/system/qcom-modem-setup.service.d/override.conf` (sondeo rápido QRTR vía `qrtr-lookup`, timeout 25 s)
  - Repo: `userspace/geoclue/99-v60-plasma.conf` → `/etc/geoclue/conf.d/99-v60-plasma.conf` (permisos de ubicación Geoclue2 para Plasma Mobile / mapas / navegador)
  - Repo: `userspace/udev/78-v60-sdx55m-mm.rules`, `userspace/modules-load.d/sdx55m.conf`
- **Háptica:**
  - Repo: `kernel/drivers/input/misc/{dw7800-haptics.c,qcom-spmi-haptics.c}`
  - Repo: `userspace/modules-load.d/haptics.conf`, `userspace/udev/72-v60-haptics.rules`

## 7. Cámaras, VCM autofoco, OIS hardware, Flash y subsistema `camss` (`S5KGW1` / `S5K3M5` / `S5K3J1`)
- **Sensores V4L2 CCI, actuadores VCM, OIS y parches CSIPHY/Flash:**
  - Repo: `kernel/drivers/media/i2c/{s5kgw1.c,s5kgw1_ois_fw.h,s5k3j1.c}` → Kernel: `drivers/media/i2c/` (`s5kgw1.c` carga el firmware completo OIS `lc898124ep3` `@0x3e` desde `s5kgw1_ois_fw.h`, verifica checksum hardware, inicializa giroscopio y expone 3 modos a 30 fps base; `s5k3m5.c`, `lc898217xc.c` ampliado con `onnn,lc898219xi`, `dw9807-vcm.c` con fix `pm_runtime`/`dw9800` y `camss-csiphy.c` con timer `300 MHz` en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`)
  - DTS: `kernel/dts/sm8250-lge-timelm.dts` (`&camss` `port@0..2`, `&cci0_i2c0` `s5kgw1` + `vcm_rear_main` `lc898219xi` + `vmvdd`/`vaf`, `&cci0_i2c1` `s5k3m5`, `&cci1_i2c0` `s5k3j1` + `vcm_front` `dw9800`/`dw9807-vcm`, `&pm8150l_flash` `led_flash_0`, `vreg_l1c_1p8`, `vreg_cam_rear_n_afvdd`, `vreg_cam_rear_n_mvdd`)
- **Perfiles de calibración `libcamera` SoftISP y WirePlumber:**
  - Repo: `userspace/libcamera/ipa/simple/{s5kgw1.yaml,s5k3m5.yaml,s5k3j1.yaml}` → `/usr/share/libcamera/ipa/simple/` (incluye `BlackLevel: 4096` y matrices 3x3 CCM multi-CCT de fábrica).
  - Repo: `userspace/wireplumber/wireplumber.conf.d/51-v60-cameras.conf` → `/etc/wireplumber/wireplumber.conf.d/` (oculta nodos V4L2 crudos `platform-ac6a000.camss` preservando Venus y nombra/prioriza las 3 cámaras `libcamera`).

## 8. Almacenamiento UFS, Initramfs y Arranque
- **Ajustes I/O y memoria balanceados:**
  - Repo: `userspace/sysctl.d/99-v60-flush.conf` (`swappiness = 40`, `vfs_cache_pressure = 50`, `dirty_writeback_centisecs = 500`) → `/etc/sysctl.d/`
  - Diagnóstico UFS: `docs/diagnostics/diagnostico_ufs.txt`
- **Initramfs, Release ROM y flasheo rápido:**
  - Repo: `initramfs/{init,pack-initramfs.sh,build-initramfs.sh}`
  - Repo: `scripts/{apply-kernel-patches.sh,build-bootimg.sh,make-vbmeta-dtbo.sh,build-rom-release.sh,flash-rom.sh}`
  - Repo: `kernel/config/timelm_defconfig`, `kernel/BASE_COMMIT.txt`
  - Guía paso a paso (estilo ROM y desde cero): `docs/INSTALL_GUIDE.md`

## 9. Mobian base limpio (SDDM + APT)
- **SDDM Wayland y sesión Plasma Mobile:**
  - Repo: `userspace/sddm/10-plasma-mobile.conf` (generado según `--no-autologin` y `--user`) → `/etc/sddm.conf.d/10-plasma-mobile.conf`
  - Repo: `userspace/systemd/system/accounts-daemon.service.d/override.conf`
- **Repositorios APT y listas modulares de paquetes:**
  - Repo: `userspace/apt/sources.list`, `userspace/apt/sources.list.d/mobian.sources`
  - Repo: `userspace/apt/packages-core.txt` (base limpia Mobian + hardware V60)
  - Repo: `userspace/apt/packages-apps.txt` (dependencias opcionales de apps gráficas V60)
  - Repo: `userspace/apt/packages-gaming.txt` (paquetes opcionales Gaming / Box64 / Waydroid)

## 10. Módulos y Apps Opcionales (`scripts/install-v60-apps.sh`)
- **Instalador modular y documentación:**
  - Repo: `scripts/install-v60-apps.sh`, `docs/OPTIONAL_APPS.md`
- **Librerías compartidas (multiidioma + config Hub + Phoc):**
  - Repo: `userspace/lib/python/{v60_i18n.py,v60_hub_common.py,v60_phoc_common.py}` → `/usr/local/lib/python3.X/dist-packages/`
- **Monitor V60 (`telemetry`):**
  - Repo: `userspace/bin/v60-telemetry.py`, `userspace/applications/system/v60-telemetry.desktop`
- **Cámara Pro V60 (`camera`):**
  - Repo: `userspace/bin/v60-camera.py`, `userspace/applications/system/v60-camera.desktop`
- **Navegación V60 y barra Android 4 botones (`nav`):**
  - Repo: `userspace/bin/{v60-nav-config.py,v60-nav-back,v60-nav-backd.py}`, `userspace/systemd/user/v60-nav-back.service`, `userspace/systemd/system/ydotoold.service`, `userspace/plasma/mobileshell/{Constants.qml,NavigationPanel.qml,Panel.qml,AppLaunch.qml}`, `userspace/applications/system/v60-nav-config.desktop`
- **Gestor de Apps V60 y Compactador de Ventanas (`app-manager`):**
  - Repo: `userspace/bin/{v60-app-manager.py,v60-phoc-ctl,v60-phoc-exec,v60-phoc-fitd.py}`, `userspace/systemd/user/v60-phoc-fit.service`, `userspace/applications/system/v60-app-manager.desktop`
- **Modo Ratón V60 (`mouse`):**
  - Repo: `userspace/bin/{mouse_touch.py,v60-mouse-ctl,v60-mouse-config.py}`, `userspace/systemd/system/v60-mouse.service`, `userspace/polkit/50-mouse-touch.rules`, `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/`, `userspace/applications/user/v60-mouse.desktop`
- **V60 Hub Flotante (`float-hub`):**
  - Repo: `userspace/bin/{v60-float-hub.py,v60-float-hubd.py,v60-float-hub-ctl}`, `userspace/systemd/user/v60-float-hub.service`, `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.v60hub/`, `userspace/applications/user/v60-float-hub.desktop`
- **Gaming opcional (`gaming`):**
  - Repo: `userspace/bin/steam`, `userspace/gaming/{steam_filedialog_fix.c,box64/*,udev/99-xbox-controller.rules,modules-load.d/joydev.conf}`, `userspace/profile.d/{turnip-gaming.sh,xbox-sdl2.sh}`, `userspace/turnip-v819/{build-pc.sh,install.sh,patch_v819.py,README.md}` (`turnip-819`), `userspace/systemd/zram-generator.conf.d/99-steam.conf`, `userspace/applications/system/{steam.desktop,steam-bigpicture.desktop}`, `userspace/applications/user/fex-steam.desktop`, `userspace/icons/*.svg`, `scripts/install-steam-arm64.sh`
- **Teclado español opcional (`es-keyboard`):**
  - Repo: `userspace/plasma/keyboard/{environment.d/90-plasma-keyboard.conf,layouts/es_ES/*,org.kde.plasma.keyboard.desktop}`

## 11. Manifiesto de Firmware Propietario
- Repo: `docs/FIRMWARE_MANIFEST.txt` (listado completo de archivos esperados en `/lib/firmware/qcom/sm8250/lge/timelm/`, `/lib/firmware/ath11k/QCA6390/hw2.0/` y `/usr/share/qcom/`).

- **GPU `msm-adreno-tz` & ZAP shader en initramfs**: `kernel/drivers/devfreq/governor_msm_adreno_tz.c`, `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
- **Perfil energético automático AC/Qi vs Batería**: `userspace/sbin/v60-power-profile`, `userspace/udev/80-v60-power-profile.rules`
- **Puente Giroscopio/Acelerómetro SLPI (`uinput`)**: `userspace/sbin/v60-gyro-uinput`, `userspace/systemd/system/v60-gyro-uinput.service`
- **Servicios RFS/EFS Módem SDX55M**: `userspace/sbin/v60-sdx55-rfsd`, `userspace/sbin/v60-sdx55-efssave`, `userspace/systemd/system/v60-sdx55-rfsd.service`, `userspace/udev/79-v60-sdx55-efssave.rules`
