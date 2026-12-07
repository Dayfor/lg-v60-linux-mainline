# LG V60 ThinQ 5G (`LM-V600TM` / `timelm`) — Linux Mainline & Mobian / Plasma Mobile 6

Port y puesta a punto de hardware en **Linux 7.2 Mainline** (basado en `omnipha/linux-qualcomm-sm8250`) y entorno **Mobian (Debian forky) + Plasma Mobile 6 (KWin Wayland)** para el **LG V60 ThinQ 5G (Snapdragon 865 / SM8250)**.

> **Nota sobre firmware propietario:** Este repositorio contiene únicamente código fuente, parches del kernel, Device Tree, scripts y configuraciones de espacio de usuario. Los blobs propietarios de firmware del LG V60 (ADSP, CDSP, SLPI, MODEM, Wi-Fi/BT, etc.) **no** están incluidos; debes extraerlos de la partición stock `/vendor/firmware` de tu propio dispositivo.

---

## Estado del hardware

| Subsistema | Controlador / Implementación | Estado |
|---|---|---|
| SoC & Almacenamiento Interno (UFS) | Qualcomm SM8250 (`ufshcd`, `ufs-qcom`) | Funcional (root en UFS `/dev/sda28`) |
| Pantalla OLED (`sw43103` 1080x2460) | `panel-lg-sw43103.c` (DSI CMD) | Funcional con control de brillo |
| Pantalla táctil (`sw42902`) | `lg-sw42902.c` | Funcional |
| Wi-Fi & Bluetooth | `ath11k_pci` + `qca6390` + `bluez` | Funcional (ahorro de energía `powersave`) |
| Carga USB-C PD y Fuel Gauge | `qcom_pm8150b_charger.c` (`SW_OVERRIDE_HC_MODE`, `0x0c` 5V–12V) + `qcom_fg.c` | Funcional (5V/9V USB-PD y reporte en `upower`) |
| USB-C DisplayPort / HDMI | `qcom-qmp-combo-phy` (`orientation-switch`) + `dp_panel.c` (`24 bpp` máx.) | Funcional (`1920x1080@60Hz` / 4K30) |
| Altavoces estéreo & Jack 3.5 mm | `tfa987x.c` + `es9218p.c` + ALSA UCM2 `LG/timelm` | Altavoces funcionales; Quad DAC/jack en ajuste |
| Háptica | `dw7800-haptics.c` + `qcom-spmi-haptics.c` | Funcional |
| Rotación automática | SLPI (`hexagonrpcd`) + `iio-sensor-proxy` + Polkit + `v60-autorotate` + QuickSetting | Funcional (al inclinar; arranque ordenado tras `hexagonrpcd`) |
| Módem 5G (`SDX55M`) & Energía | `mhi-pci-generic` (suspensión M3) + `pcie_aspm=powersupersave` + tope GPU 587 MHz | Funcional (ahorro activo, sin cortes UVLO con Steam) |

---

## Estructura del repositorio

```text
lg-v60-linux-mainline/
├── docs/
│   └── HARDWARE_NOTES.md          # Notas técnicas, fallos resueltos y detalles de registro
├── initramfs/
│   └── init                       # Script init de initramfs para arranque desde UFS interno
├── kernel/
│   ├── BASE_COMMIT.txt            # URL del repo base y hash exacto del commit de partida
│   ├── config/timelm_defconfig    # savedefconfig completo del kernel Linux 7.2 para timelm
│   ├── drivers/                   # Drivers nuevos fuera del árbol base
│   │   ├── gpu/drm/panel/panel-lg-sw43103.c
│   │   ├── input/misc/{dw7800-haptics.c,qcom-spmi-haptics.c}
│   │   ├── input/touchscreen/lg-sw42902.c
│   │   └── sound/soc/codecs/{es9218p.c,es9218p.h}
│   ├── dts/sm8250-lge-timelm.dts  # Device Tree principal del LG V60
│   └── patches/
│       └── 0001-lge-timelm-sm8250-mainline.patch
├── scripts/
│   ├── apply-kernel-patches.sh    # Aplica parches, DTS, drivers y defconfig sobre linux-qualcomm-sm8250
│   ├── build-bootimg.sh           # Empaqueta boot.img Header v2 + firma AVB (96 MB)
│   └── install-userspace.sh       # Despliega scripts, servicios, udev, UCM2 y QuickSettings en Mobian
└── userspace/
    ├── alsa-ucm2/LG/timelm/       # Perfiles ALSA UCM2 (TFA987x + ES9218P + WCD9385)
    ├── bin/                       # Utilidades v60-* (autorotate, nav-back, hdmi-dock, perf, scale, mouse)
    ├── gaming/                    # steam_filedialog_fix.c (shim de diálogo de archivos para Steam)
    ├── networkmanager/            # 10-v60-usb.conf y 80-v60-wifi-powersave.conf
    ├── plasma/                    # Quick Settings (rotación, ratón, escala), powerdevilrc, parche barra atrás
    ├── polkit/                    # Regla Polkit para SensorProxy en sesión Wayland user@1000
    ├── profile.d/                 # Variables Mesa Turnip / Vulkan y SDL2
    ├── sbin/                      # v60-power-tune, v60-sensor-kick, v60-waydroid-sync
    ├── systemd/{system,user}/     # Servicios systemd del sistema y sesión de usuario
    └── udev/                      # Reglas udev para backlight, jack, haptics, módem y sensores
```

---

## Compilación del kernel

1. Clona el árbol base indicado en `kernel/BASE_COMMIT.txt`:
   ```bash
   git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
   cd linux-qualcomm-sm8250
   git checkout 0b0656221b17347cbb27b13cf29a2ae0afce5653
   ```
2. Aplica los parches, Device Tree, drivers nuevos y `timelm_defconfig`:
   ```bash
   ./scripts/apply-kernel-patches.sh /ruta/a/linux-qualcomm-sm8250
   ```
3. Compila para ARM64:
   ```bash
   make -C /ruta/a/linux-qualcomm-sm8250 ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig
   make -C /ruta/a/linux-qualcomm-sm8250 -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs
   ```
4. Empaqueta la imagen `boot.img` con pie AVB (requiere `mkbootimg` y `avbtool`):
   ```bash
   ./scripts/build-bootimg.sh \
     /ruta/a/linux-qualcomm-sm8250/arch/arm64/boot/Image.gz \
     /ruta/a/linux-qualcomm-sm8250/arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dtb \
     /ruta/a/initramfs.cpio.gz \
     boot-v60-mainline.img
   ```
5. Flashea en la ranura activa (por ejemplo `boot_b`):
   ```bash
   fastboot flash boot_b boot-v60-mainline.img
   fastboot reboot
   ```

## Instalación de herramientas en Mobian (en el teléfono)

Copia este repositorio al LG V60 y ejecuta como superusuario:
```bash
sudo ./scripts/install-userspace.sh mobian
```
Para habilitar el botón **Atrás** estilo Android en la barra de navegación de Plasma Mobile, aplica `userspace/plasma/mobileshell/NavigationPanel.qml.patch` en `/usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/` (desactivando `prefer :/org/kde/plasma/private/mobileshell/` en `qmldir`).
