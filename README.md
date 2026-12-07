# LG V60 ThinQ 5G (`LM-V600TM` / `timelm`) — Linux Mainline & Mobian / Plasma Mobile 6

Port y puesta a punto completa en **Linux 7.2 Mainline** (`omnipha/linux-qualcomm-sm8250`) y **Mobian (Debian forky) + Plasma Mobile 6 (KWin Wayland)** para el **LG V60 ThinQ 5G (Snapdragon 865 / SM8250)**.

Para localizar rápidamente cualquier archivo o subsistema dentro de este repositorio, consulta el índice completo en [`docs/INDEX.md`](docs/INDEX.md).

> **Nota sobre firmware propietario:** Este repositorio contiene únicamente código fuente, parches, Device Tree, manifiestos y configuraciones de sistema. Los blobs propietarios de firmware del LG V60 (ADSP, CDSP, SLPI, MODEM, QCA6390 Wi-Fi/BT, etc.) **no** están incluidos; puedes ver exactamente qué archivos hacen falta en [`docs/FIRMWARE_MANIFEST.txt`](docs/FIRMWARE_MANIFEST.txt) para extraerlos de tu propio `/vendor/firmware`.

---

## Estado del hardware

| Subsistema | Controlador / Implementación | Estado |
|---|---|---|
| SoC & Almacenamiento Interno (UFS) | `ufshcd`, `ufs-qcom` + `60-ufs-writethrough.rules` | Funcional (root en UFS `/dev/sda28`) |
| Pantalla OLED (`sw43103` 1080x2460) | `panel-lg-sw43103.c` (DSI CMD) | Funcional con brillo por backlight |
| Pantalla táctil (`sw42902`) | `lg-sw42902.c` | Funcional |
| Wi-Fi & Bluetooth | `ath11k_pci` + `qca6390` + `bluez` | Funcional (`wifi.powersave = 3`) |
| Carga USB-C PD y Fuel Gauge | `qcom_pm8150b_charger.c` (`SW_OVERRIDE_HC_MODE`, `0x0c` 5V–12V) + `qcom_fg.c` | Funcional (5V/9V USB-PD y reporte en `upower`) |
| USB-C DisplayPort / HDMI | `qcom-qmp-combo-phy` (`orientation-switch`) + `dp_panel.c` (`24 bpp` máx.) | Funcional (`1920x1080@60Hz` / 4K30) |
| Altavoces estéreo & Jack 3.5 mm | `tfa987x.c` + `es9218p.c` + ALSA UCM2 (`LG/timelm` + `conf.d/sm8250`) | Altavoces funcionales; Quad DAC/jack en ajuste |
| Háptica | `dw7800-haptics.c` + `qcom-spmi-haptics.c` | Funcional |
| Rotación automática & SLPI | `hexagonrpcd` (`0001-v60-virt-dir-readdir.patch`) + `iio-sensor-proxy` + Polkit + `v60-autorotate` | Funcional (al inclinar; QuickSetting propio) |
| Módem 5G (`SDX55M`) & Energía | `mhi-pci-generic` (M3 suspend) + `pcie_aspm=powersupersave` + tope GPU 587 MHz | Funcional (ahorro activo, sin cortes UVLO con Steam) |

---

## Estructura del repositorio

```text
lg-v60-linux-mainline/
├── docs/
│   ├── INDEX.md                       # Índice maestro por subsistema (ruta repo <-> ruta sistema/kernel)
│   ├── HARDWARE_NOTES.md              # Notas técnicas críticas y registro de soluciones
│   ├── FIRMWARE_MANIFEST.txt          # Lista exacta de blobs propietarios necesarios (sin binarios)
│   └── diagnostics/                   # Diagnósticos históricos (UFS, carga USB-PD, Steam UVLO)
├── hexagonrpc/
│   ├── BASE_COMMIT.txt                # Repo base linux-msm/hexagonrpc y commit exacto
│   ├── 0001-v60-virt-dir-readdir.patch # Parche virt_dir_readdir necesario para SLPI del V60
│   └── cross-arm64.txt                # Archivo cross-compile Meson ARM64
├── initramfs/
│   ├── init                           # Script init para arranque directo desde UFS interno
│   └── pack-initramfs.sh              # Empaquetado de initramfs.cpio.gz
├── kernel/
│   ├── BASE_COMMIT.txt                # URL del repo base y hash exacto del kernel
│   ├── config/timelm_defconfig        # savedefconfig completo Linux 7.2 para timelm
│   ├── drivers/                       # Drivers nuevos (sw43103, sw42902, dw7800, spmi-haptics, es9218p)
│   ├── dts/sm8250-lge-timelm.dts      # Device Tree principal del LG V60
│   ├── dts/experimental/              # timelm_oc_870mhz.dts (experimental, ver notas UVLO)
│   └── patches/0001-lge-timelm-sm8250-mainline.patch
├── scripts/
│   ├── apply-kernel-patches.sh        # Aplica parches, DTS, drivers y defconfig al kernel
│   ├── build-bootimg.sh               # Empaqueta boot.img Header v2 + firma AVB (96 MB)
│   └── install-userspace.sh           # Despliega todo userspace/ en Mobian
└── userspace/
    ├── alsa-ucm2/                     # Perfiles LG/timelm y symlink conf.d/sm8250/LG V60 ThinQ.conf
    ├── applications/                  # Accesos .desktop (v60-mouse, steam, fex-steam)
    ├── bin/                           # Scripts v60-*, mouse_touch.py, wrapper steam
    ├── gaming/                        # steam_filedialog_fix.c + box64 (box64.box64rc, binfmt.d)
    ├── modules-load.d/                # Módulos haptics, joydev, sdx55m, uinput
    ├── networkmanager/                # 10-v60-usb.conf, 80-v60-wifi-powersave.conf
    ├── plasma/                        # QuickSettings, teclado es_ES, powerdevilrc, parches mobileshell
    ├── polkit/                        # Reglas Polkit (SensorProxy y mouse_touch)
    ├── profile.d/                     # Variables Mesa Turnip / Vulkan y SDL2
    ├── sbin/                          # v60-power-tune, v60-sensor-kick, v60-waydroid-sync
    ├── sysctl.d/                      # 99-v60-flush.conf
    ├── systemd/{system,user}/         # Unidades y drop-ins override.conf
    └── udev/                          # Reglas udev completas (UFS, haptics, jack, módem, BT, Xbox, backlight, sensores)
```

---

## Compilación

### 1. Kernel Linux (`boot.img`)
```bash
git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
cd linux-qualcomm-sm8250
git checkout 0b0656221b17347cbb27b13cf29a2ae0afce5653

../lg-v60-linux-mainline/scripts/apply-kernel-patches.sh .
make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig
make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs

../lg-v60-linux-mainline/scripts/build-bootimg.sh \
  arch/arm64/boot/Image.gz \
  arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dtb \
  /ruta/a/initramfs.cpio.gz \
  boot-v60-mainline.img

fastboot flash boot_b boot-v60-mainline.img
fastboot reboot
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
Copia el binario `build-arm64/hexagonrpcd/hexagonrpcd` resultante a `/usr/local/bin/hexagonrpcd` en el teléfono.

### 3. Espacio de usuario en Mobian
```bash
sudo ./scripts/install-userspace.sh mobian
```
Y aplica manualmente los dos parches de QML en `/usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/` (`NavigationPanel.qml.patch` y `qmldir.patch`) si deseas el botón **Atrás** estilo Android en la barra inferior.
