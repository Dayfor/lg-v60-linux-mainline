# Guía de instalación — LG V60 ThinQ 5G (`LM-V600TM` / `timelm`)

Esta guía cubre tanto la **instalación directa estilo ROM** (mediante paquetes de Release por `fastboot`) como la **compilación e instalación limpia desde cero** con Mobian + Plasma Mobile 6.

---

## Opción A — Instalar como cualquier ROM (`fastboot`)

Recomendada si ya tienes los archivos binarios publicados en **GitHub Releases** (`boot.img`, `recovery.img`, `dtbo.img`, `vbmeta.img` y opcionalmente `rootfs.img`).

### Requisitos previos
- LG V60 ThinQ (`timelm`) con el **bootloader desbloqueado**.
- PC con `fastboot` instalado (`android-tools`).
- Respaldo previo de tus datos (flashear `rootfs.img` en `userdata` borra la partición interna).

### Pasos de flasheo
1. Descarga del Release `boot.img`, `recovery.img`, `dtbo.img`, `vbmeta.img`, `rootfs.img` y `SHA256SUMS.txt` en una carpeta (por ejemplo `./release`).
2. Reinicia el LG V60 en modo `fastboot` / `fastbootd` y conéctalo al PC por USB.
3. Ejecuta desde la raíz de este repositorio:
   ```bash
   ./scripts/flash-rom.sh --release-dir ./release --slot b --flash-userdata
   ```
   *(Flashea automáticamente `recovery_b` si `recovery.img` está presente; usa `--no-recovery` para omitirlo. Si solo quieres actualizar el kernel conservando tu sistema actual en `userdata`, omite `--flash-userdata`).*
4. **Primer arranque (si `rootfs.img` venía compactado):** abre una terminal o entra por SSH y expande el sistema de archivos para usar toda la memoria interna UFS:
   ```bash
   sudo resize2fs /dev/sda28
   ```
5. **Firmware propietario (no redistribuible en Git):** extrae de un **KDZ oficial virgen del `LM-V600TM`** (válido tanto de **Android 11 como de Android 12 o 13**, sin incluir particiones únicas del dispositivo como `modemst1`/`modemst2`/`fsg`/`persist`) los archivos listados en [`docs/FIRMWARE_MANIFEST.txt`](FIRMWARE_MANIFEST.txt) hacia `/lib/firmware/qcom/sm8250/lge/timelm/`, `/lib/firmware/ath11k/QCA6390/hw2.0/` y `/usr/share/qcom/`.

---

## Opción B — Compilar y preparar Mobian limpio desde cero

### Requisitos en el PC de compilación
- Toolchain ARM64: `aarch64-linux-gnu-gcc`, `make`, `meson`, `ninja`, `cpio`, `gzip`.
- Herramientas Android/AVB: `mkbootimg`, `avbtool`, `img2simg` (`android-sdk-libsparse-utils`), `e2fsprogs` (`e2fsck`, `tune2fs`, `resize2fs`), `fastboot`.

### Paso 1: Extraer firmware propietario y registro SLPI (automático desde `slot a` o desde KDZ virgen)
- **Método automático directo en el teléfono (`slot a` stock -> `slot b` Mobian):** si conservas el sistema Android stock intacto en la ranura `a`, basta clonar este repositorio en Mobian y ejecutar `sudo ./scripts/install-userspace.sh` (o `sudo ./scripts/extract-stock-firmware.sh --slot a`). El script monta `vendor_a` (incluyendo particiones dinámicas `super` en Android 12/13) y `modem_a` en **solo lectura (`ro`)**, extrae únicamente los blobs de `docs/FIRMWARE_MANIFEST.txt` sin tocar datos personales ni particiones únicas (`modemst1`/`modemst2`/`fsg`/`persist`), y enlaza todos los drivers en automático.
- **Método offline desde PC (KDZ oficial virgen del `LM-V600TM`):**
1. Obtén un **KDZ oficial virgen del `LM-V600TM`** (o las imágenes limpias `vendor`/`modem` del dispositivo) y extrae únicamente los blobs listados en [`docs/FIRMWARE_MANIFEST.txt`](FIRMWARE_MANIFEST.txt) hacia `/lib/firmware/...` y `/usr/share/qcom/` en el rootfs destino.
2. **Privacidad e integridad:** nunca incluyas datos personales ni particiones únicas del equipo (`modemst1`, `modemst2`, `fsg`, `fsc`, `persist` o `ftm`, que contienen IMEI, direcciones MAC y calibraciones privadas).
3. **Compatibilidad Android 11, 12 y 13:** son igualmente válidos los blobs extraídos de KDZ oficiales de **Android 11, Android 12 o Android 13**, ya que LG mantuvo sin cambios los binarios del BSP de Qualcomm (**ADSP, CDSP, SLPI, GPU Adreno 650, Venus y QCA6390**) entre esas versiones:
   - **Android 11:** la imagen `vendor` se extrae y monta directamente tras desempaquetar el KDZ/DZ.
   - **Android 12 / 13:** `vendor` viene empaquetado dentro de particiones dinámicas (`super.img`), por lo que requiere extraer primero `vendor_a.img` mediante `lpunpack` antes de montarlo.

### Paso 2: Preparar la imagen raíz Mobian (`forky`) limpia
1. Toma una imagen base limpia de **Mobian (`forky`)** para ARM64 (o créala con `debootstrap`/`debos`) y asígnale la etiqueta **`mobian_root`**:
   ```bash
   sudo tune2fs -L mobian_root rootfs.raw.img
   ```
2. Copia `userspace/apt/sources.list` y `userspace/apt/sources.list.d/*` al rootfs, e instala únicamente los paquetes base limpios de `userspace/apt/packages-core.txt`:
   ```bash
   sudo apt update
   grep -vE '^\s*#|^\s*$' userspace/apt/packages-core.txt | sudo xargs -r apt install -y
   ```
   *(Opcional)* Si también vas a usar las apps gráficas V60 (`v60-telemetry`, `v60-nav-config`, `v60-app-manager`, `v60-float-hub`) o el módulo Gaming (`box64`/`waydroid`), instala además `userspace/apt/packages-apps.txt` y/o `userspace/apt/packages-gaming.txt` (con `sudo dpkg --add-architecture armhf` antes de `apt update` si necesitas `libc6:armhf`).
3. Copia tus blobs de firmware según `docs/FIRMWARE_MANIFEST.txt`.
4. Configura `/etc/fstab` apuntando por `UUID` a `/dev/sda28` (nunca uses `LABEL=nuraos` de la microSD para el sistema raíz).

### Paso 3: Compilar Kernel, módulos y `hexagonrpcd`
1. **Kernel Linux 7.2:**
   ```bash
   git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
   cd linux-qualcomm-sm8250
   git checkout ca4cf2a27f8b83ac58292521d30d7b215a1e04f5

   ../lg-v60-linux-mainline/scripts/apply-kernel-patches.sh .
   make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig
   make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs modules
   make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- INSTALL_MOD_PATH=/ruta/al/rootfs modules_install
   ```
2. **Demonio SLPI `hexagonrpcd`:**
   ```bash
   git clone https://github.com/linux-msm/hexagonrpc.git
   cd hexagonrpc
   git checkout 3702396f3ef64a9e56af3aabc4d926f7007dd7ea
   git apply ../lg-v60-linux-mainline/hexagonrpc/0001-v60-virt-dir-readdir.patch
   meson setup build-arm64 --cross-file ../lg-v60-linux-mainline/hexagonrpc/cross-arm64.txt
   ninja -C build-arm64
<<<<<<< HEAD
   # Instala build-arm64/hexagonrpcd/hexagonrpcd en /usr/local/bin/hexagonrpcd dentro del rootfs
=======
   # Instala build-arm64/hexagonrpcd/hexagonrpcd en /usr/bin/hexagonrpcd dentro del rootfs
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
   ```

### Paso 4: Construir `initramfs` y empaquetar el Release ROM
1. Genera `initramfs.cpio.gz` usando un binario **`busybox` estático de ARM64** (por ejemplo del paquete `busybox-static:arm64`):
   ```bash
   ./initramfs/build-initramfs.sh /ruta/a/busybox-arm64 initramfs.cpio.gz
   ```
2. Genera la carpeta completa lista para flashear o subir a GitHub Releases:
   ```bash
   ./scripts/build-rom-release.sh \
     --kernel ../linux-qualcomm-sm8250/arch/arm64/boot/Image.gz \
     --dtb ../linux-qualcomm-sm8250/arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dtb \
     --initramfs ./initramfs.cpio.gz \
     --recovery /ruta/a/recovery.img \
     --raw-rootfs /ruta/a/rootfs.raw.img \
     --shrink-rootfs \
     --out-dir ./release-out
   ```
   *(Omite `--raw-rootfs` si solo quieres empaquetar `boot.img`, `dtbo.img` y `vbmeta.img`).*
3. Flashea al dispositivo con `./scripts/flash-rom.sh --release-dir ./release-out --slot b --flash-userdata`.

### Paso 5: Instalar soporte hardware base y elegir módulos opcionales
Una vez arrancado en Mobian (o dentro de `chroot` antes de empaquetar `rootfs.img`), ejecuta:
```bash
# Base hardware limpia (sin apps opcionales, sin gaming ni ajustes personales):
sudo ./scripts/install-userspace.sh --user mobian --core-only
# (Ejecuta automáticamente ./scripts/link-drivers.sh para enlazar módulos, firmware, UCM2, libcamera y SLPI)

# O en terminal interactiva para que te pregunte qué extras opcionales añadir:
sudo ./scripts/install-userspace.sh --user mobian
```
Y en la sesión del usuario, activa los servicios base de sesión:
```bash
<<<<<<< HEAD
systemctl --user enable --now v60-hdmi-dock.service v60-jack-switch.service
```

**Opciones adicionales modularizadas (`./scripts/install-v60-apps.sh`):**
- **Apps gráficas V60 (`--pack apps` o por módulo):** Monitor V60 (`telemetry`), Cámara Pro V60 (`camera`), Barra Android de 4 botones + Atrás (`nav`), Gestor de Apps + Compactador de Ventanas (`app-manager`), Modo Ratón táctil (`mouse`) y Hub Flotante (`float-hub`). Consulta [`docs/OPTIONAL_APPS.md`](OPTIONAL_APPS.md).
=======
systemctl --user enable --now v60-autorotate.service v60-hdmi-dock.service v60-jack-switch.service
```

**Opciones adicionales modularizadas (`./scripts/install-v60-apps.sh`):**
- **Apps gráficas V60 (`--pack apps` o por módulo):** Monitor V60 (`telemetry`), Barra Android de 4 botones + Atrás (`nav`), Gestor de Apps + Compactador de Ventanas (`app-manager`), Modo Ratón táctil (`mouse`) y Hub Flotante (`float-hub`). Consulta [`docs/OPTIONAL_APPS.md`](OPTIONAL_APPS.md).
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
- **Gaming (`gaming`):** `sudo ./scripts/install-v60-apps.sh gaming` instala el wrapper `/usr/local/bin/steam`, env Turnip/SDL (`turnip-819` si `turnip-v60-819.tar.gz` está presente), `steam_filedialog_fix.so`, reglas Box64, ZRAM `1.5x` y `/swapfile-ufs`. Si deseas Steam ARM64 + FEX, ejecuta además `./scripts/install-steam-arm64.sh`.
- **Teclado virtual español (`es-keyboard`):** `sudo ./scripts/install-v60-apps.sh es-keyboard`.
- **Waydroid:** ejecuta `sudo waydroid init` (con las imágenes de Lineage/Waydroid) y habilita `waydroid-container.service`.

### Nota sobre sensores SLPI (`sns_reg.conf`)
`hexagonrpcd` mapea `/vendor/etc/sensors/sns_reg_config` hacia `/usr/share/qcom/sensors/sns_reg.conf`. Asegúrate de que exista esa copia (`cp -a /usr/share/qcom/sensors/sns_reg_config /usr/share/qcom/sensors/sns_reg.conf`) con propietario `fastrpc:fastrpc` y que el paquete `iio-sensor-proxy` esté compilado con soporte `libssc` (Debian forky `>= 3.9-1`).
