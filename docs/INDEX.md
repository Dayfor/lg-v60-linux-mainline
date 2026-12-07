# Índice maestro del proyecto LG V60 ThinQ (`timelm`)

Guía de búsqueda rápida por subsistema. Cada sección indica los archivos exactos **dentro de este repositorio** y su **ruta destino** en el árbol del kernel o en el teléfono (Mobian).

---

## 1. Carga, batería USB-PD y Fuel Gauge (`PM8150B`)
- **Parches del kernel (`drivers/power/supply/qcom_pm8150b_charger.c`, `qcom_fg.c`):**
  - En este repo: `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`, `kernel/dts/sm8250-lge-timelm.dts`
  - Qué resuelve: rango continuo `5V–12V` (`0x0c`), modo `SW_OVERRIDE_HC_MODE` (`CMD_ICL_OVERRIDE = 0`) para superar 500 mA, lectura de contratos `tcpm-source-psy-*` (`USB-PD`), limpieza de reintentos APSD, exposición de `CHARGE_FULL`/`CHARGE_NOW`/`ENERGY_FULL_DESIGN` para `upower`.
- **Notas y diagnóstico histórico:**
  - `docs/HARDWARE_NOTES.md` (sección 2)
  - `docs/diagnostics/diagnostico_carga.txt`

## 2. Consumo de energía, GPU 587 MHz y reinicios UVLO (Steam)
- **Control de energía y frecuencia GPU/CPU en arranque:**
  - Repo: `userspace/sbin/v60-power-tune` → Sistema: `/usr/local/sbin/v60-power-tune`
  - Repo: `userspace/systemd/system/v60-power-tune.service` → Sistema: `/etc/systemd/system/v60-power-tune.service`
  - Repo: `userspace/bin/v60-perf` → Sistema: `/usr/local/bin/v60-perf`
  - Qué resuelve: fija GPU Adreno 650 a 587 MHz stock (`587000000`), `pcie_aspm=powersupersave`, `power/control=auto` (suspensión M3 del módem SDX55M), `power_save` Wi-Fi, bloqueo de `nfc0`.
- **Configuración de suspensión y pantalla Plasma:**
  - Repo: `userspace/plasma/config/powerdevilrc` → Usuario: `~/.config/powerdevilrc`
- **DTS experimental OC 870 MHz (referencia no activa por defecto):**
  - Repo: `kernel/dts/experimental/timelm_oc_870mhz.dts` (ver `docs/diagnostics/diagnostico_reinicio_steam.txt` sobre riesgo UVLO con batería baja).

## 3. Pantalla OLED (`sw43103`), táctil (`sw42902`) y salida USB-C HDMI/DP
- **Drivers nuevos y parches DRM/PHY/DP:**
  - Repo: `kernel/drivers/gpu/drm/panel/panel-lg-sw43103.c` → Kernel: `drivers/gpu/drm/panel/`
  - Repo: `kernel/drivers/input/touchscreen/lg-sw42902.c` → Kernel: `drivers/input/touchscreen/`
  - Parche DP/PHY en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`: `dp_panel.c` (`max_supported_bpp = 24`), `phy-qcom-qmp-combo.c` (`pipe_clk`), `sm8250-lge-timelm.dts` (`orientation-switch;`).
- **Control seguro de HDMI / Dock y brillo OLED:**
  - Repo: `userspace/bin/v60-hdmi-dock` → Sistema: `/usr/local/bin/v60-hdmi-dock`
  - Repo: `userspace/systemd/user/v60-hdmi-dock.service` → Usuario: `~/.config/systemd/user/v60-hdmi-dock.service`
  - Repo: `userspace/udev/80-v60-backlight.rules` → Sistema: `/etc/udev/rules.d/80-v60-backlight.rules`
  - Repo: `userspace/bin/v60-scale` → Sistema: `/usr/local/bin/v60-scale`
  - QuickSetting escala: `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.v60scale/` → `/usr/share/plasma/quicksettings/`

## 4. Audio, Altavoces estéreo (`TFA987x`), Quad DAC (`ES9218P`) y Jack 3.5 mm
- **Drivers y parches ASoC:**
  - Repo: `kernel/drivers/sound/soc/codecs/es9218p.c`, `es9218p.h` → Kernel: `sound/soc/codecs/`
  - `tfa987x.c`, `Kconfig`, `Makefile` en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
- **Perfil ALSA UCM2:**
  - Repo: `userspace/alsa-ucm2/LG/timelm/{timelm.conf,HiFi.conf}` → Sistema: `/usr/share/alsa/ucm2/LG/timelm/`
  - Repo (symlink): `userspace/alsa-ucm2/conf.d/sm8250/LG V60 ThinQ.conf` → Sistema: `/usr/share/alsa/ucm2/conf.d/sm8250/LG V60 ThinQ.conf`
- **Conmutador de jack 3.5 mm:**
  - Repo: `userspace/bin/v60-jack-switch` → Sistema: `/usr/local/bin/v60-jack-switch`
  - Repo: `userspace/systemd/user/v60-jack-switch.service` → Usuario: `~/.config/systemd/user/v60-jack-switch.service`
  - Repo: `userspace/udev/72-v60-jack.rules` → Sistema: `/etc/udev/rules.d/72-v60-jack.rules`

## 5. Rotación automática, Sensores SLPI y `hexagonrpc`
- **Parche de directorio virtual para SLPI (`hexagonrpcd`):**
  - Repo: `hexagonrpc/BASE_COMMIT.txt`, `hexagonrpc/0001-v60-virt-dir-readdir.patch`, `hexagonrpc/cross-arm64.txt`
- **Servicio `hexagonrpcd`, orden de arranque de sensores y Polkit:**
  - Repo: `userspace/systemd/system/hexagonrpcd.service`, `hexagonrpcd.service.d/override.conf` → `/etc/systemd/system/`
  - Repo: `userspace/systemd/system/iio-sensor-proxy.service.d/override.conf` → `/etc/systemd/system/iio-sensor-proxy.service.d/`
  - Repo: `userspace/sbin/v60-sensor-kick`, `userspace/systemd/system/v60-sensor-kick.service` → `/usr/local/sbin/` y `/etc/systemd/system/`
  - Repo: `userspace/polkit/50-v60-sensor-proxy.rules` → `/etc/polkit-1/rules.d/`
  - Repo: `userspace/udev/81-v60-ssc-sensors.rules` → `/etc/udev/rules.d/`
- **Demonio de rotación y botón en barra superior:**
  - Repo: `userspace/bin/v60-autorotate`, `userspace/bin/v60-autorotate-ctl` → `/usr/local/bin/`
  - Repo: `userspace/systemd/user/v60-autorotate.service` → `~/.config/systemd/user/`
  - Repo: `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui/main.qml` → `/usr/share/plasma/quicksettings/org.kde.plasma.quicksetting.screenrotation/contents/ui/`

## 6. Wi-Fi (`ath11k`), Bluetooth (`QCA6390`), USB y Módem 5G (`SDX55M`)
- **Wi-Fi / Bluetooth / USB:**
  - Repo: `userspace/networkmanager/10-v60-usb.conf`, `80-v60-wifi-powersave.conf` → `/etc/NetworkManager/conf.d/`
  - Repo: `userspace/udev/99-qca6390-bt-nosuspend.rules` → `/etc/udev/rules.d/`
- **Módem 5G (`SDX55M`):**
  - Parches `mhi/host/sahara.c` y DTS en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
  - Repo: `userspace/bin/v60-modem-setup` → `/usr/local/bin/v60-modem-setup`
  - Repo: `userspace/systemd/system/qcom-modem-setup.service.d/override.conf` → `/etc/systemd/system/`
  - Repo: `userspace/udev/78-v60-sdx55m-mm.rules` → `/etc/udev/rules.d/`
  - Repo: `userspace/modules-load.d/sdx55m.conf` → `/etc/modules-load.d/`
- **Háptica:**
  - Repo: `kernel/drivers/input/misc/{dw7800-haptics.c,qcom-spmi-haptics.c}`
  - Repo: `userspace/modules-load.d/haptics.conf`, `userspace/udev/72-v60-haptics.rules`

## 7. Almacenamiento UFS, Initramfs y Arranque
- **Parches UFS y optimización I/O:**
  - Parches `ufshcd.c` y `ufs-qcom.c` en `kernel/patches/0001-lge-timelm-sm8250-mainline.patch`
  - Repo: `userspace/udev/60-ufs-writethrough.rules` → `/etc/udev/rules.d/`
  - Repo: `userspace/sysctl.d/99-v60-flush.conf` → `/etc/sysctl.d/`
  - Diagnóstico UFS: `docs/diagnostics/diagnostico_ufs.txt`
- **Initramfs, Release ROM y flasheo rápido:**
  - Repo: `initramfs/init`, `initramfs/pack-initramfs.sh`, `initramfs/build-initramfs.sh`
  - Repo: `scripts/apply-kernel-patches.sh`, `scripts/build-bootimg.sh`, `scripts/make-vbmeta-dtbo.sh`, `scripts/build-rom-release.sh`, `scripts/flash-rom.sh`
  - Repo: `kernel/config/timelm_defconfig`, `kernel/BASE_COMMIT.txt`
  - Guía paso a paso (estilo ROM y desde cero): `docs/INSTALL_GUIDE.md`

## 8. Plasma Mobile 6: SDDM, Navegación Atrás, Modo Ratón y Teclado
- **Autologin SDDM Wayland y sesión Plasma Mobile:**
  - Repo: `userspace/sddm/10-plasma-mobile.conf` → `/etc/sddm.conf.d/10-plasma-mobile.conf`
- **Repositorios APT y lista reproducible de paquetes:**
  - Repo: `userspace/apt/sources.list`, `userspace/apt/sources.list.d/`, `userspace/apt/packages-manual.txt`
- **Botón Atrás estilo Android y `qmldir`:**
  - Repo: `userspace/bin/v60-nav-back` → `/usr/local/bin/v60-nav-back`
  - Repo: `userspace/plasma/mobileshell/{NavigationPanel.qml.patch,qmldir.patch}` → `/usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/`
- **Modo Ratón virtual (`uinput`) y toque:**
  - Repo: `userspace/bin/mouse_touch.py` → `~/mouse_touch.py`
  - Repo: `userspace/bin/v60-mouse-ctl` → `/usr/local/bin/v60-mouse-ctl`
  - Repo: `userspace/systemd/system/v60-mouse.service`, `userspace/polkit/50-mouse-touch.rules`, `userspace/modules-load.d/uinput.conf`
  - QuickSetting & acceso directo: `userspace/plasma/quicksettings/org.kde.plasma.quicksetting.v60mouse/`, `userspace/applications/user/v60-mouse.desktop`
- **Teclado virtual español y entorno:**
  - Repo: `userspace/plasma/keyboard/environment.d/90-plasma-keyboard.conf` → `~/.config/environment.d/`
  - Repo: `userspace/plasma/keyboard/layouts/es_ES/` → `~/.local/share/plasma/keyboard/layouts/`
  - Repo: `userspace/plasma/keyboard/org.kde.plasma.keyboard.desktop` → `~/.local/share/applications/`
- **Varios:** `userspace/systemd/system/accounts-daemon.service.d/override.conf`

## 9. Gaming (Steam, Turnip, Box64, Mandos) y Waydroid
- **Steam / Mesa Turnip / Box64:**
  - Repo: `userspace/bin/steam`, `userspace/gaming/steam_filedialog_fix.c`
  - Repo: `userspace/profile.d/{turnip-gaming.sh,xbox-sdl2.sh}`
  - Repo: `userspace/modules-load.d/joydev.conf`, `userspace/udev/99-xbox-controller.rules`
  - Repo: `userspace/gaming/box64/{box64.box64rc,binfmt.d/box32.conf,binfmt.d/box64.conf}`
  - Repo: `userspace/applications/system/{steam.desktop,steam-bigpicture.desktop}`, `userspace/applications/user/fex-steam.desktop`
- **Waydroid:**
  - Repo: `userspace/sbin/v60-waydroid-sync` → `/usr/local/sbin/v60-waydroid-sync`

## 10. Manifiesto de Firmware Propietario
- Repo: `docs/FIRMWARE_MANIFEST.txt` (listado completo de archivos esperados en `/lib/firmware/qcom/sm8250/lge/timelm/`, `/lib/firmware/ath11k/QCA6390/hw2.0/` y `/usr/share/qcom/`).
