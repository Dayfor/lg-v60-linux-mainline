# Installation Guide — LG V60 ThinQ 5G (`LM-V600TM` / `timelm`)

This guide covers both **direct ROM-style installation** (via GitHub Releases and `fastboot`) and **building a clean Mobian + Plasma Mobile 6 setup from source**.

---

## Option A — ROM-Style Install (`fastboot`)

Recommended when using the prebuilt assets from **GitHub Releases** (`boot.img`, `recovery.img`, `dtbo.img`, `vbmeta.img`, `mobian-v60-timelm-rootfs.img.zst`, and `SHA256SUMS.txt`).

### Prerequisites
- LG V60 ThinQ (`timelm`) with an **unlocked bootloader**.
- PC with `fastboot` (`android-tools`) and `zstd`.
- Back up your personal data (flashing `userdata` wipes internal storage).

### Steps
1. Download the release assets into a folder (e.g. `./release`).
2. Decompress the rootfs image:
   ```bash
   zstd -d ./release/mobian-v60-timelm-rootfs.img.zst -o ./release/mobian-v60-timelm-rootfs.img
   ```
3. Reboot the LG V60 into `fastboot` / `fastbootd` and connect via USB.
4. Run from the repository root:
   ```bash
   ./scripts/flash-rom.sh --release-dir ./release --slot b --flash-userdata
   ```
   *(Flashes `recovery_b` automatically if `recovery.img` is present; pass `--no-recovery` to skip. To update only the kernel while keeping your existing `userdata`, omit `--flash-userdata`.)*
5. **First boot:** the **V60 Setup Wizard** (`v60-first-boot-wizard.py`) launches automatically on Plasma Mobile 6. From that window you can:
   - Choose language, display scale, battery charge limit (`80–100%`), `ufw` firewall, and SSH.
   - Extract stock firmware read-only from your own Android slot (`slot a`) and link all hardware drivers.
   - Install all V60 apps, pick them one by one, or uninstall them anytime.
   - Run automatic post-setup verification (`scripts/v60-verify-live.sh`).

*(If you ever need to expand the root filesystem manually, run `sudo resize2fs /dev/sda28`.)*

---

## Option B — Build & Prepare Clean Mobian from Source

### Host Build Requirements
- ARM64 cross-toolchain: `aarch64-linux-gnu-gcc`, `make`, `meson`, `ninja`, `cpio`, `gzip`, `zstd`.
- Android/AVB tools: `mkbootimg`, `avbtool`, `img2simg` (`android-sdk-libsparse-utils`), `e2fsprogs` (`e2fsck`, `tune2fs`, `resize2fs`), `fastboot`.

### Step 1: Extract Proprietary Firmware & SLPI Registry
- **On-device automatic method (`slot a` stock → `slot b` Mobian):** if stock Android remains intact on slot `a`, run `sudo ./scripts/extract-stock-firmware.sh --slot a` (also invoked by the First-Boot Wizard). It mounts `vendor_a` (including dynamic `super` partitions on Android 12/13) and `modem_a` **read-only (`ro`)**, copies only the blobs listed in [`docs/FIRMWARE_MANIFEST.txt`](FIRMWARE_MANIFEST.txt), and never touches personal data or unique partitions (`modemst1`, `modemst2`, `fsg`, `fsc`, `persist`, `ftm`).
- **Offline PC method (clean official `LM-V600TM` KDZ):**
  - Blobs from **Android 11, 12, or 13** stock KDZs are all valid (Qualcomm BSP binaries for ADSP, CDSP, SLPI, Adreno 650, Venus, and QCA6390 are unchanged across those releases).
  - On **Android 12/13**, extract `vendor_a.img` from `super.img` using `lpunpack` before mounting read-only.

### Step 2: Prepare a Clean Mobian (`forky`) Rootfs
1. Start from a clean **Mobian (`forky`) ARM64** image and label it **`mobian_root`**:
   ```bash
   sudo tune2fs -L mobian_root rootfs.raw.img
   ```
2. Copy `userspace/apt/sources.list` and `userspace/apt/sources.list.d/*`, then install base packages from `userspace/apt/packages-core.txt`:
   ```bash
   sudo apt update
   grep -vE '^\s*#|^\s*$' userspace/apt/packages-core.txt | sudo xargs -r apt install -y
   ```
   *(Optional)* Install `userspace/apt/packages-apps.txt` and/or `userspace/apt/packages-gaming.txt` as needed.
3. Ensure `/etc/fstab` references `/dev/sda28` by `UUID` (never `LABEL=nuraos` on microSD).

### Step 3: Build Kernel, Modules & `hexagonrpcd`
1. **Linux 7.2 Kernel:**
   ```bash
   git clone https://github.com/omnipha/linux-qualcomm-sm8250.git
   cd linux-qualcomm-sm8250
   git checkout ca4cf2a27f8b83ac58292521d30d7b215a1e04f5

   ../lg-v60-linux-mainline/scripts/apply-kernel-patches.sh .
   make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- timelm_defconfig
   make -j$(nproc) ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- Image.gz dtbs modules
   make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- INSTALL_MOD_PATH=/path/to/rootfs modules_install
   ```
   > **Usrmerge safety:** always package kernel module tarballs under `usr/lib/modules/7.2.0/` (never `lib/modules/7.2.0/`), preserving Debian's `/lib -> usr/lib` symlink.
2. **SLPI Daemon (`hexagonrpcd`):**
   ```bash
   git clone https://github.com/linux-msm/hexagonrpc.git
   cd hexagonrpc
   git checkout 3702396f3ef64a9e56af3aabc4d926f7007dd7ea
   git apply ../lg-v60-linux-mainline/hexagonrpc/0001-v60-virt-dir-readdir.patch
   meson setup build-arm64 --cross-file ../lg-v60-linux-mainline/hexagonrpc/cross-arm64.txt
   ninja -C build-arm64
   ```

### Step 4: Build `initramfs` & Package the Release
```bash
./initramfs/build-initramfs.sh /path/to/busybox-arm64 initramfs.cpio.gz

./scripts/build-rom-release.sh \
  --kernel ../linux-qualcomm-sm8250/arch/arm64/boot/Image.gz \
  --dtb ../linux-qualcomm-sm8250/arch/arm64/boot/dts/qcom/sm8250-lge-timelm.dtb \
  --initramfs ./initramfs.cpio.gz \
  --recovery /path/to/recovery.img \
  --raw-rootfs /path/to/rootfs.raw.img \
  --shrink-rootfs \
  --out-dir ./release-out

# Optional: embed the 6-page First-Boot Setup Wizard + clean /opt/v60-repo
sudo ./scripts/integrate-first-boot-rootfs.sh ./release-out/mobian-v60-timelm-rootfs.img
```

### Step 5: Link Base Hardware Support & Optional Apps
```bash
# Clean hardware base (no optional apps or personal settings):
sudo ./scripts/install-userspace.sh --user mobian --core-only

# User-session base services:
systemctl --user enable --now v60-hdmi-dock.service v60-jack-switch.service

# Optional apps (all, one-by-one, or remove):
sudo ./scripts/install-v60-apps.sh
```
See [`docs/OPTIONAL_APPS.md`](OPTIONAL_APPS.md) for the full module catalog.
