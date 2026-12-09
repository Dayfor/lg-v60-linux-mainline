# Guía de instalación — LG V60 ThinQ 5G (`LM-V600TM` / `timelm`)

Esta guía cubre tanto la **instalación directa estilo ROM** (mediante paquetes de Release por `fastboot`) como la **compilación y empaquetado completo desde cero**.

---

## Opción A — Instalar como cualquier ROM (`fastboot`)

Recomendada si ya tienes los archivos binarios publicados en **GitHub Releases** (`boot.img`, `dtbo.img`, `vbmeta.img` y opcionalmente `rootfs.img`).

### Requisitos previos
- LG V60 ThinQ (`timelm`) con el **bootloader desbloqueado**.
- PC con `fastboot` instalado (`android-tools`).
- Respaldo previo de tus datos (flashear `rootfs.img` en `userdata` borra la partición interna).

### Pasos de flasheo
1. Descarga del Release `boot.img`, `dtbo.img`, `vbmeta.img`, `rootfs.img` y `SHA256SUMS.txt` en una carpeta (por ejemplo `./release`).
2. Reinicia el LG V60 en modo `fastboot` / `fastbootd` y conéctalo al PC por USB.
3. Ejecuta desde la raíz de este repositorio:
   ```bash
   ./scripts/flash-rom.sh --release-dir ./release --slot b --flash-userdata
   ```
   *(Si solo quieres actualizar el kernel conservando tu sistema actual en `userdata`, omite `--flash-userdata`).*
4. **Primer arranque (si `rootfs.img` venía compactado):** abre una terminal o entra por SSH y expande el sistema de archivos para usar toda la memoria interna UFS:
   ```bash
   sudo resize2fs /dev/sda28
   ```
5. **Firmware propietario (si el Release no incluye blobs redistribuibles):** asegúrate de copiar en `/lib/firmware/qcom/sm8250/lge/timelm/`, `/lib/firmware/ath11k/QCA6390/hw2.0/` y `/usr/share/qcom/` los archivos indicados en [`docs/FIRMWARE_MANIFEST.txt`](FIRMWARE_MANIFEST.txt) extraídos de tu `/vendor/firmware` stock.

---

## Opción B — Compilar y empaquetar la ROM desde cero

### Requisitos en el PC de compilación
- Toolchain ARM64: `aarch64-linux-gnu-gcc`, `make`, `meson`, `ninja`, `cpio`, `gzip`.
- Herramientas Android/AVB: `mkbootimg`, `avbtool`, `img2simg` (`android-sdk-libsparse-utils`), `e2fsprogs` (`e2fsck`, `tune2fs`, `resize2fs`), `fastboot`.

### Paso 1: Extraer firmware propietario y registro SLPI
Desde un respaldo de `/vendor` del LG V60 stock, recopila los blobs listados en [`docs/FIRMWARE_MANIFEST.txt`](FIRMWARE_MANIFEST.txt) para ubicarlos dentro del rootfs destino (`/lib/firmware/...` y `/usr/share/qcom/`).

### Paso 2: Preparar la imagen raíz Mobian (`forky` ARM64)
1. Toma una imagen base de **Mobian (`forky`)** para ARM64 (o crea el rootfs con `debootstrap`/`debos`) y asígnale la etiqueta **`mobian_root`**:
   ```bash
   sudo tune2fs -L mobian_root rootfs.raw.img
   ```
2. Habilita la arquitectura `armhf` (requerida por `libc6:armhf`), copia `userspace/apt/sources.list` y `userspace/apt/sources.list.d/*` al rootfs, e instala los paquetes listados en `userspace/apt/packages-manual.txt`:
   ```bash
   sudo dpkg --add-architecture armhf
   sudo apt update
   grep -vE '^\s*#|^\s*$' userspace/apt/packages-manual.txt | sudo xargs -r apt install -y
   ```
3. Copia tus blobs de firmware según `docs/FIRMWARE_MANIFEST.txt`.
4. Configura `/etc/fstab` apuntando por `UUID` a `/dev/sda28` (no uses `LABEL=nuraos` de microSD) y configura swap (`/swapfile` + `zram0`).

### Paso 3: Compilar Kernel, módulos y `hexagonrpcd`
1. **Kernel Linux 7.2:**
   ```bash
   git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
   cd linux-qualcomm-sm8250
   git checkout 0b0656221b17347cbb27b13cf29a2ae0afce5653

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
   # Instala build-arm64/hexagonrpcd/hexagonrpcd en /usr/local/bin/hexagonrpcd dentro del rootfs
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
     --raw-rootfs /ruta/a/rootfs.raw.img \
     --shrink-rootfs \
     --out-dir ./release-out
   ```
   *(Omite `--raw-rootfs` si solo quieres empaquetar `boot.img`, `dtbo.img` y `vbmeta.img`).*
3. Flashea al dispositivo con `./scripts/flash-rom.sh --release-dir ./release-out --slot b --flash-userdata`.

### Paso 5: Instalar utilidades de espacio de usuario en el LG V60
Una vez arrancado en Mobian (o dentro de `chroot` antes de empaquetar `rootfs.img`), ejecuta:
```bash
sudo ./scripts/install-userspace.sh mobian
systemctl --user enable --now v60-autorotate.service v60-jack-switch.service v60-nav-back.service
```
**Opcionales recomendados:**
- **Botón Atrás estilo Android:** aplica `userspace/plasma/mobileshell/NavigationPanel.qml.patch` y `qmldir.patch` en `/usr/lib/aarch64-linux-gnu/qt6/qml/org/kde/plasma/private/mobileshell/` y reinicia `plasma-plasmashell.service`.
- **Waydroid:** ejecuta `sudo waydroid init` (con las imágenes de Lineage/Waydroid) y habilita `waydroid-container.service`.
- **Steam / Box64:** `install-userspace.sh` ya compila `steam_filedialog_fix.so` e instala el wrapper `/usr/local/bin/steam`; instala `box64` (desde el repo APT incluido `userspace/apt/sources.list.d/box64.list`) para ejecutar Steam/juegos x86_64.

### Nota sobre sensores SLPI (`sns_reg.conf`)
`hexagonrpcd` mapea `/vendor/etc/sensors/sns_reg_config` hacia `/usr/share/qcom/sensors/sns_reg.conf`. Asegúrate de que exista esa copia (`cp -a /usr/share/qcom/sensors/sns_reg_config /usr/share/qcom/sensors/sns_reg.conf`) con propietario `fastrpc:fastrpc` y que el paquete `iio-sensor-proxy` esté compilado con soporte `libssc` (Debian forky `>= 3.9-1`).
