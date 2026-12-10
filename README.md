# LG V60 ThinQ 5G (`LM-V600TM` / `timelm`) — Linux Mainline & Mobian / Plasma Mobile 6

Port y puesta a punto completa en **Linux 7.2 Mainline** (`omnipha/linux-qualcomm-sm8250`) y **Mobian (Debian forky) + Plasma Mobile 6 (KWin Wayland)** para el **LG V60 ThinQ 5G (Snapdragon 865 / SM8250)**.

- **Guía completa paso a paso (estilo ROM y desde cero):** [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md)
- **Índice maestro de búsqueda por subsistema:** [`docs/INDEX.md`](docs/INDEX.md)

> **Nota sobre GitHub y firmware:** Este repositorio Git almacena únicamente código fuente, parches, scripts y configuraciones (sin archivos gigantes ni credenciales personales). Los archivos `.img` grandes (`boot.img`, `dtbo.img`, `vbmeta.img`, `rootfs.img`) se generan con `scripts/build-rom-release.sh` para subirlos a **GitHub Releases**, y la lista exacta de blobs propietarios requeridos desde `/vendor/firmware` está en [`docs/FIRMWARE_MANIFEST.txt`](docs/FIRMWARE_MANIFEST.txt).

---

## Instalación rápida tipo ROM (GitHub Releases + `fastboot`)

Con el bootloader del LG V60 desbloqueado y los archivos descargados en `./release`:

```bash
./scripts/flash-rom.sh --release-dir ./release --slot b --flash-userdata
```

Este comando verifica `SHA256SUMS.txt`, flashea `vbmeta_b`, `dtbo_b`, `boot_b` y `rootfs.img` en `userdata` (`/dev/sda28`), activa la ranura `b` y reinicia el teléfono. Consulta todos los detalles en [`docs/INSTALL_GUIDE.md`](docs/INSTALL_GUIDE.md).

---

## Estado del hardware

| Subsistema | Controlador / Implementación | Estado |
|---|---|---|
| SoC & Almacenamiento Interno (UFS) | `ufshcd`, `ufs-qcom` + `60-ufs-writethrough.rules` | Funcional (root en UFS `/dev/sda28`) |
| Pantalla OLED (`sw43103` 1080x2460) | `panel-lg-sw43103.c` (DSI CMD) | Funcional con brillo por backlight |
| Pantalla táctil (`sw42902`) | `lg-sw42902.c` | Funcional |
| Wi-Fi & Bluetooth | `ath11k_pci` + `qca6390` + `bluez` | Funcional (`wifi.powersave = 2` + aislamiento PCIe/UART para estabilidad) |
| Carga USB-C PD y Fuel Gauge | `qcom_pm8150b_charger.c` (`SW_OVERRIDE_HC_MODE`, `0x0c` 5V–12V) + `qcom_fg.c` | Funcional (5V/9V USB-PD y reporte en `upower`) |
| USB-C DisplayPort / HDMI | `qcom-qmp-combo-phy` (`orientation-switch`) + `dp_panel.c` (`24 bpp` máx.) | Funcional (`1920x1080@60Hz` / 4K30) |
| Altavoces estéreo & Jack 3.5 mm | `tfa987x.c` + `es9218p.c` + ALSA UCM2 (`LG/timelm` + `conf.d/sm8250`) | Altavoces funcionales; Quad DAC/jack en ajuste |
| Háptica | `dw7800-haptics.c` + `qcom-spmi-haptics.c` | Funcional |
| Rotación automática & SLPI | `hexagonrpcd` (`0001-v60-virt-dir-readdir.patch`) + `iio-sensor-proxy` + Polkit + `v60-autorotate` | Funcional (al inclinar; QuickSetting propio) |
| Módem 5G (`SDX55M`) & Energía | `mhi-pci-generic` (M3 suspend) + `pcie_aspm=powersupersave` + tope GPU 587 MHz | Funcional (ahorro activo, sin cortes UVLO con Steam) |

---

## Compilación y empaquetado desde cero

### 1. Kernel Linux (`Image.gz`, `dtbs`, módulos)
```bash
git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
cd linux-qualcomm-sm8250
git checkout 0b0656221b17347cbb27b13cf29a2ae0afce5653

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

### 4. Espacio de usuario y paquetes en Mobian
- Copia el repositorio al teléfono con `rsync -a` o `tar` (evita `scp -r` para preservar enlaces simbólicos).
- Configura APT habilitando multiarch `armhf` (necesario para `libc6:armhf` / Box32) e instala los paquetes:
  ```bash
  sudo dpkg --add-architecture armhf
  sudo cp userspace/apt/sources.list /etc/apt/sources.list
  sudo cp userspace/apt/sources.list.d/* /etc/apt/sources.list.d/
  sudo apt update
  grep -vE '^\s*#|^\s*$' userspace/apt/packages-manual.txt | sudo xargs -r apt install -y
  ```
- Aplica la configuración de userspace (udev, ALSA UCM2, SDDM autologin en Plasma Mobile 6, QuickSettings y servicios):
  ```bash
  sudo ./scripts/install-userspace.sh mobian
  systemctl --user enable --now v60-autorotate.service v60-jack-switch.service v60-nav-back.service
  ```
- *(Opcional)* Instalar el cliente oficial **Steam ARM64 (`steamrtarm64` + FEX)**:
  ```bash
  ./scripts/install-steam-arm64.sh
  ```

---

## Gestión de Memoria para Gaming (`steamrtarm64` + FEX-Emu)

Dado que el **LG V60 ThinQ 5G (Qualcomm Snapdragon 865 Kryo 585 / SM8250)** cuenta con **8 GB de RAM LPDDR5**, ejecutar el cliente oficial de Steam y juegos `x86_64` traducidos mediante **FEX-Emu** requiere una jerarquía de memoria escalonada para evitar cierres por falta de memoria (`OOM`) sin degradar el almacenamiento UFS ni provocar tirones:

| Nivel | Dispositivo / Recurso | Capacidad | Algoritmo / Parámetros | Prioridad | Función |
|---|---|---|---|---|---|
| **1** | **RAM Física (LPDDR5)** | 8 GB | Acceso directo | — | Juego activo, KWin Wayland y traducción FEX |
| **2** | **ZRAM (`/dev/zram0`)** | ~11.1 GB (`1.5x` RAM) | Compresión `zstd` (`systemd-zram-generator`) | `100` | Compresión ultrarrápida en RAM antes de tocar disco |
| **3** | **Swapfile (`/swapfile-ufs`)** | 8 GB | Archivo contiguo en UFS (`/dev/sda28`) | `10` | Respaldo de emergencia para títulos AAA pesados |

### Ajustes del Kernel (`sysctl.d/99-zram-steam.conf`)

El script `scripts/install-userspace.sh` despliega automáticamente esta configuración junto con los siguientes parámetros de kernel optimizados para ZRAM y cargas de trabajo con FEX:

- `vm.swappiness = 180` — Prioriza el intercambio hacia la ZRAM comprimida (`zstd`) frente a la expulsión agresiva de caché activa.
- `vm.page-cluster = 0` — Elimina la lectura anticipada (*read-ahead*) innecesaria, ideal para bloques comprimidos en RAM sin latencia mecánica.
- `vm.watermark_boost_factor = 0` y `vm.watermark_scale_factor = 125` — Evita micro-tirones (*stuttering*) al reclamar memoria de forma progresiva bajo picos de carga.
- `vm.vfs_cache_pressure = 200` — Libera rápidamente la caché de inodos y directorios generada por FEX-Emu y Steam al leer miles de librerías `x86_64`.

---

## Utilidades Gráficas de Espacio de Usuario (PyQt6)

El instalador `scripts/install-userspace.sh` despliega automáticamente dos herramientas nativas diseñadas para el uso táctil en **Plasma Mobile 6 / Phosh**:

- **Gestor de Apps V60 (`v60-app-manager.py`)**: Control de procesos y consumo de RAM en tiempo real, cierre limpio/forzado, limpieza de caché y restablecimiento de datos (`dconf` + Flatpak), gestión de permisos Flatpak en vivo y aislamiento de `compatdata`/`shadercache` por AppID para juegos de Steam sin comprometer paquetes críticos del sistema.
- **Barra de Navegación y Botones Atrás (`v60-nav-config.py` + `v60-nav-backd.py`)**: Demonio en segundo plano (`v60-nav-back.service`) y panel táctil para configurar la barra virtual de 4 botones (Atrás, Inicio, Recientes y Cerrar).
