# LG V60 ThinQ 5G (`LM-V600TM` / `timelm`) — Linux Mainline & Mobian / Plasma Mobile 6

Port y puesta a punto en **Linux 7.2 Mainline** (`omnipha/linux-qualcomm-sm8250`) y **Mobian (Debian forky) + Plasma Mobile 6 (KWin Wayland)** para el **LG V60 ThinQ 5G (Snapdragon 865 / SM8250)**.

- **Guía completa paso a paso (estilo ROM y desde cero):** [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md)
- **Índice maestro de búsqueda por subsistema:** [`docs/INDEX.md`](docs/INDEX.md)
- **Módulos y utilidades opcionales (`install-v60-apps.sh`):** [`docs/OPTIONAL_APPS.md`](docs/OPTIONAL_APPS.md)

> **Nota sobre GitHub y firmware:** Este repositorio Git almacena únicamente código fuente, parches, scripts y configuraciones (sin imágenes `.img` gigantes ni configuraciones personales). La instalación base (`scripts/install-userspace.sh`) deja un sistema **Mobian + Plasma Mobile 6 limpio** con el soporte hardware del V60, permitiendo elegir aparte apps opcionales, modo gaming o teclado español personalizado. Los `.img` grandes se generan con `scripts/build-rom-release.sh` para **GitHub Releases**, y la lista de blobs propietarios está en [`docs/FIRMWARE_MANIFEST.txt`](docs/FIRMWARE_MANIFEST.txt) (deben extraerse de un **KDZ oficial virgen del `LM-V600TM`** —válido de **Android 11, 12 o 13**, usando `lpunpack` sobre `super.img` en Android 12/13— sin incluir datos personales ni particiones únicas del equipo).

---

## Instalación rápida tipo ROM (GitHub Releases + `fastboot`)

Con el bootloader del LG V60 desbloqueado y los archivos descargados en `./release`:

```bash
./scripts/flash-rom.sh --release-dir ./release --slot b --flash-userdata
```

Este comando verifica `SHA256SUMS.txt`, flashea `vbmeta_b`, `dtbo_b`, `boot_b`, `recovery_b` (si está presente `recovery.img`) y `rootfs.img` en `userdata` (`/dev/sda28`), activa la ranura `b` y reinicia el teléfono. Consulta todos los detalles en [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md).

---

## Estado del hardware

| Subsistema | Controlador / Implementación | Estado |
|---|---|---|
| SoC & Almacenamiento Interno (UFS) | `ufshcd`, `ufs-qcom` (`write back` nativo + `sysctl` balanceado) | Funcional (root en UFS `/dev/sda28`) |
| Pantalla OLED (`sw43103` 1080x2460) | `panel-lg-sw43103.c` (DSI CMD) | Funcional con brillo por backlight |
| Pantalla táctil (`sw42902`) y Stylus Wacom AES | `lg-sw42902.c` (`BTN_TOOL_PEN`, presión 4096, inclinación, `dev_pm_ops` + `enable_irq_wake`) | Funcional (táctil + lápiz AES + wakeup) |
| Wi-Fi, Bluetooth, NFC & Radio FM | `ath11k_pci` + `qca6390` + `bluez` (`BT_LE`, `BT_RFCOMM`, `BT_BNEP`, `wifi.powersave = 2`, `iw power_save off`, PCIe `on` estable, `ClassicBondedOnly = true`) + `v60-fix-plasma-wifi` (parche idempotente al bucle ON/OFF de `plasma-nm`) + `nxp-nci-i2c` (`@0x28` en `&i2c1`, `nfc0`) + `radio-rtc6226` (`@0x64` en `&i2c15`) | Funcional (audio BT HFP/BLE + Wi-Fi estable + NFC + módulo FM V4L2) |
| Carga USB-C PD y Fuel Gauge | `qcom_pm8150b_charger.c` (`RCHG 98%`, `AICL 4.3V`, `try-power-role = "sink"`, `SW_OVERRIDE_HC_MODE`, `0x0c` 5V–12V, `DCIN` habilitado) + `qcom_fg.c` (`BATT_MONOTONIC_SOC` sin saltos tras reinicio + compensación térmica stock) + modo carga apagado (`chargerlogo`) en `initramfs` + `v60-thermal-manager.sh` | Funcional (sin saltos de batería, respeta TCPM USB-PD y protege por temperatura) |
| Carga inalámbrica Qi (`IDT P9222`) | `idtp9222_charger.c` (`&i2c4` `@0x61`, BPP/EPP + FOD, GPIOs `11`/`83`/`pm8150b_2`) | Soportado en kernel/DTS (`power_supply/wireless`) |
| Switches Hall / Funda Dual Screen | `gpio-keys-cover` (`SW_LID` GPIO 126, `SW_TABLET_MODE` GPIO 134, `SW_DOCK` GPIO 121) | Soportado en DTS |
| Cámara trasera gran angular (`s5k3m5`) | `samsung,s5k3m5` en `&cci0_i2c1` + `camss` + `libcamera` SoftISP (`FD650` + `s5k3m5.yaml` con CCM fábrica) | Funcional (`4208x3120` @ 30 fps con `cam` + matriz color 3x3) |
| Cámara trasera principal 64/16 MP (`s5kgw1`) | `s5kgw1.c` + `s5kgw1_ois_fw.h` (`@0x3d`, C-PHY 3 tríos `1.248 Gbps`, 3 modos a 30 fps base: `4624x3468`, `4624x2600@30/60`, `2320x1304@30/120`, ganancia `1..16 << 5`) + VCM `lc898219xi` + **OIS `lc898124ep3` (`@0x3e`, firmware stock + checksum + gyro)** + Flash V4L2 + `s5kgw1.yaml` (CCM) + `51-v60-cameras.conf` | Funcional (exposición 33.3 ms + OIS hardware completo + AF/Flash + CCM + predeterminada en PipeWire) |
| Cámara frontal 10 MP (`s5k3j1`) | `s5k3j1.c` (`@0x2d`, D-PHY 4 carriles `905.6 Mbps`, modos `3648x2736@30` y `3648x2052@30`, `rotation = <90>`, ganancia `1..16 << 5`) + VCM `dw9800` (`dw9807-vcm.c` tolerante a fallos `pm_runtime`) + `s5k3j1.yaml` (CCM) | Funcional (orientación correcta + 2 modos + AF + CCM) |
| USB-C DisplayPort / HDMI | `qcom-qmp-combo-phy` (`orientation-switch`) + `dp_panel.c` (`24 bpp` máx.) + `v60-hdmi-dock` | Funcional (`1920x1080@60Hz` / 4K30) |
| Altavoces estéreo, Jack 3.5 mm & Audio DP | `tfa987x.c` (boost 10V `tfa98xx.cnt` + TDM 24-bit) + `es9218p.c` (24-bit/192 kHz, `ESS_0103`, cambio en vivo Normal/HiFi2/AUX) + `q6dsp-lpass-ports.c`/`sm8250.c` + PipeWire (`50-v60-audio-hires`, `51-v60-speaker-dsp`) + ALSA UCM2 (`LG/timelm` + `VoiceCall` + `Mic2` ASMR stock) + `v60-audio-ctl` | Altavoces 10V DSP, llamadas (`VoiceCall`), audio DP, Quad DAC Hi-Res 24-bit/192 kHz bit-perfect, mic headset y ASMR `AMIC1+AMIC5` |
| Háptica | `dw7800-haptics.c` + `qcom-spmi-haptics.c` | Funcional |
| Rotación automática, Giroscopio & SLPI | `hexagonrpcd` (`0001-v60-virt-dir-readdir.patch` + `sns_reg_version`/`sensors_list.txt` de `sns` en solo lectura) + `iio-sensor-proxy` + `v60-sensor-kick` (`Before=sddm.service`) + **rotación automática nativa de KWin / Plasma Mobile** + brillo automático soportado + `v60-gyro-uinput` (`libssc2` -> `/dev/uinput`) | Funcional (rotación y brillo automático nativos sin daemon externo + giroscopio real en juegos) |
| Energía, CPU, GPU & Térmica PMIC | `governor_msm_adreno_tz.c` (`msm-adreno-tz`, 8 OPPs + `a650_zap.*`/`sqe`/`gmu` en `initramfs`) + `llcc_bwmon` + `cpu_bwmon` + `SCHED_CLUSTER`/`UCLAMP`/`MGLRU`/`TEO`/`TCP_BBR` + `QCOM_SPMI_ADC_TM5=y` built-in + `v60-power-profile` (gobernador stock `msm-adreno-tz` 8 OPPs en AC y batería) + `v60-thermal-manager.sh` | Escalado dinámico Adreno 650 (`150–800 MHz`) en AC y batería |
| Módem 5G SDX55M & Periféricos Gaming | `rmtfs_mem` en DTS + `v60-sdx55-rfsd` + `v60-sdx55-efssave` + drivers built-in (`=y`) PS4/PS5/Nintendo/Xbox con Force Feedback + `exFAT`/`NTFS3` | EFS persistente + mandos y almacenamiento plug-and-play |

---

## Compilación e instalación limpia desde cero

### 1. Kernel Linux (`Image.gz`, `dtbs`, módulos)
```bash
git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
cd linux-qualcomm-sm8250
git checkout ca4cf2a27f8b83ac58292521d30d7b215a1e04f5

../lg-v60-linux-mainline/scripts/apply-kernel-patches.sh .
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs modules
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- INSTALL_MOD_PATH=/ruta/al/rootfs modules_install
```

### 2. Demonio de sensores SLPI (`hexagonrpcd`)
```bash
git clone https://github.com/linux-msm/hexagonrpc.git
cd hexagonrpc
git checkout 3702396f3ef64a9e56af3aabc4d926f7007dd7ea
git apply ../lg-v60-linux-mainline/hexagonrpc/0001-v60-virt-dir-readdir.patch
meson setup build-arm64 --cross-file ../lg-v60-linux-mainline/hexagonrpc/cross-arm64.txt
ninja -C build-arm64
```

### 3. `initramfs` y paquete Release completo (`boot.img`, `dtbo.img`, `vbmeta.img`, `rootfs.img`)
```bash
./initramfs/build-initramfs.sh /ruta/a/busybox-arm64 initramfs.cpio.gz

./scripts/build-rom-release.sh \
  --kernel ../linux-qualcomm-sm8250/arch/arm64/boot/Image.gz \
  --dtb ../linux-qualcomm-sm8250/arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dtb \
  --initramfs ./initramfs.cpio.gz \
  --raw-rootfs /ruta/a/rootfs.raw.img \
  --shrink-rootfs \
  --out-dir ./release-out
```
*(Si solo generas `boot.img`, omite `--raw-rootfs`, o usa por separado `scripts/build-bootimg.sh` y `scripts/make-vbmeta-dtbo.sh`).*

### 4. Instalación limpia de Mobian en el dispositivo
1. Copia el repositorio al teléfono con `rsync -a` o `tar` (evita `scp -r` para preservar enlaces simbólicos).
2. Instala únicamente los paquetes base limpios (`packages-core.txt`):
   ```bash
   sudo cp userspace/apt/sources.list /etc/apt/sources.list
   sudo cp userspace/apt/sources.list.d/* /etc/apt/sources.list.d/
   sudo apt update
   grep -vE '^\s*#|^\s*$' userspace/apt/packages-core.txt | sudo xargs -r apt install -y
   ```
3. Configura todo el sistema en un solo comando (módulos del kernel, dependencias base APT, extracción en solo lectura de firmware/sensores `sns`/EFS y enlace de drivers):
   ```bash
   sudo ./scripts/setup-v60.sh
   ```
   También puedes ejecutar `install-userspace.sh` directamente para una base limpia Mobian + hardware V60 (sin apps extra, sin Gaming/Steam ni ajustes personales):
   ```bash
   # En terminal interactiva pregunta si quieres añadir extras opcionales:
   sudo ./scripts/install-userspace.sh --user mobian

   # O de forma 100% desatendida (solo base limpia Mobian + hardware V60):
   sudo ./scripts/install-userspace.sh --user mobian --core-only
   # Extrae blobs en solo lectura desde slot A (extract-stock-firmware.sh) y enlaza módulos, firmware, UCM2, libcamera y SLPI (link-drivers.sh)
   ```
4. En la sesión gráfica del usuario, activa los servicios base de sesión (la rotación automática es nativa de KWin/Plasma Mobile):
   ```bash
   systemctl --user enable --now v60-hdmi-dock.service v60-jack-switch.service
   ```

---

## Módulos y Apps Opcionales (`install-v60-apps.sh`)

Después de tener Mobian base limpio, puedes instalar o desinstalar cualquier utilidad adicional por separado o por packs usando [`scripts/install-v60-apps.sh`](scripts/install-v60-apps.sh) — instala automáticamente las dependencias APT de Debian/Mobian que falten (`python3-pyqt6`, `python3-psutil`, `ydotool`, `gir1.2-gtklayershell-0.1`, `libgtk-layer-shell0`, `v4l-utils`, `squashfs-tools`, `zstd`, `curl`, `vulkan-tools`, etc.). Ver detalles en [`docs/OPTIONAL_APPS.md`](docs/OPTIONAL_APPS.md):

```bash
# Ver módulos disponibles y su estado
./scripts/install-v60-apps.sh --list

# Instalar el pack completo de las 7 apps gráficas V60
sudo ./scripts/install-v60-apps.sh --pack apps

# Instalar módulos puntuales (ej: mouse + float-hub, gaming, o teclado es_ES)
sudo ./scripts/install-v60-apps.sh mouse float-hub
sudo ./scripts/install-v60-apps.sh gaming
sudo ./scripts/install-v60-apps.sh es-keyboard

# Desinstalar cualquier módulo limpiamente
sudo ./scripts/install-v60-apps.sh --remove float-hub
```

- **Pantallas HDMI / DP V60 (`v60-display-ctl.py` — instalada en la base hardware `--core-only`)**: App gráfica PyQt6 sin terminal para USB-C DisplayPort 1.4 HBR3 (presets rápidos `4K@60Hz`, `4K@30Hz`, `2K QHD`, `Ultrawide`, `1080p`, `720p`, lista EDID completa, modos Escritorio PC / Espejo / Extendido / Solo Móvil, escala, rotación, Audio TV HDMI, apagado seguro del OLED y Touchpad).
- **Monitor V60 (`telemetry` — `v60-telemetry.py`)**: Monitorización de CPU/GPU/RAM/batería/red/disco y procesos bajo demanda.
- **Cámara Pro V60 (`camera` — `v60-camera.py`)**: App nativa GTK4 multi-lente (`Main 16MP OIS` / `Ultra-Wide 13MP` / `Front 10MP`), selector de resolución, controles manuales PRO (foco VCM `0..1023`, ganancia ISO `1..16`, exposición), Flash/Linterna, micro Estándar/ASMR y video MP4 H.264 por hardware (`v4l2h264enc` Venus).
- **Navegación V60 (`nav` — `v60-nav-config.py` + `v60-nav-backd.py` + QML)**: Barra Android de 4 botones (rotación lateral en horizontal, sin tapar ventanas), botón Atrás configurable por app y vibración háptica.
- **Gestor de Apps V60 (`app-manager` — `v60-app-manager.py` + `v60-phoc-*`)**: RAM en vivo, cachés, permisos Flatpak, delegación de juegos y compactador de ventanas por app (`kwinrulesrc` + escala interna por ventana).
- **Modo Ratón V60 (`mouse` — `v60-mouse-config.py` + `mouse_touch.py`)**: Puntero táctil `uinput` consciente de la rotación + QuickSetting y botón Asistente.
- **V60 Hub Flotante (`float-hub` — `v60-float-hub.py` + `v60-float-hubd.py`)**: Mando virtual Xbox 360 (`uinput`) + teclado/ratón multitáctil en overlay `GtkLayerShell`, telemetría HUD y salida DisplayPort.
- **Gaming opcional (`gaming`)**: Entorno **Steam ARM64 oficial de Valve + Modo Steam Deck DRM + FSR Hub** mediante [`scripts/install-v60-steamdeck.sh`](scripts/install-v60-steamdeck.sh) y [`scripts/install-v60-fsr-hub.sh`](scripts/install-v60-fsr-hub.sh), Turnip Stable (Mesa 26.2.6), mandos Xbox (`xbox-sdl2.sh` + `99-xbox-controller.rules`), ZRAM `lz4` (`99-steam.conf`) y creación opcional de `/swapfile-ufs` (8 GB).
- **Teclado español opcional (`es-keyboard`)**: Layout personalizado `es_ES` para Plasma Keyboard con corrector `hunspell-es`.
- **Multiidioma automático (`v60_i18n.py`)**: Todas las apps gráficas, `.desktop` y QuickSettings detectan automáticamente el idioma del sistema (`es` / `en`).

---

## Créditos y Atribuciones

Este proyecto se apoya en el trabajo de **Linux Mainline**, **omnipha (`linux-qualcomm-sm8250`)**, el código GPLv2 del kernel stock de **LG Electronics (`LM-V600TM`)**, **Mobian / Debian**, **KDE Plasma Mobile 6**, **linux-msm (`hexagonrpc`, `pd-mapper`, `qrtr`)**, **libcamera**, **PipeWire / WirePlumber / ALSA UCM2**, **Mesa Freedreno / Turnip**, **Valve Steam ARM64 / Gamescope**, **FEX-Emu**, **Box64**, **DXVK / VKD3D-Proton / CachyOS Proton**, **MangoHud** y **Waydroid**.

Consulta la lista completa de fuentes, licencias y avisos sobre blobs propietarios en **[`CREDITS.md`](CREDITS.md)**.
