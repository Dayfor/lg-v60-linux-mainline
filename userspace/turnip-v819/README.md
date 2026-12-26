# Mesa Turnip Custom Build (v819 Profile) — LG V60 ThinQ (SM8250)

Custom **Mesa Turnip** build linked natively to the Linux 7.2 Mainline **`msm`** DRM/KMS subsystem for the **Adreno 650 (`a6xx_gen3`)** GPU and **Qualcomm Snapdragon 865 / Kryo 585 (`Cortex-A77`)** CPU.

## Included Optimizations (`patch_v819.py`)
1. **Vulkan dynamic descriptors (`tu_device.cc`)**: `UpdateAfterBind` limits raised to `1048576` for optimal DXVK 2.x and VKD3D compatibility.
2. **Adreno 650 hardware (`freedreno_devices.py` / `a6xx_gen3`)**:
   - `has_8bpp_ubwc = True` (8-bit UBWC bandwidth compression enabled).
   - `lrz_track_quirk = False` (directional Low Resolution Z-buffer tracking without unnecessary invalidations).
   - `instr_cache_size = 127` (instruction cache aligned with `a6xx_gen3`).

## Cross-Building from PC (Debian `forky` / Distrobox)
```bash
./build-pc.sh
```
Outputs `~/turnip-v60-pc/turnip-v60-819.tar.gz`.

## Installing on the LG V60 (Mobian)
```bash
./install.sh ~/turnip-v60-819.tar.gz
```

## Usage
- **Terminal / Emulators:** `turnip-819 <application>`
- **Steam (Launch Options):** `turnip-819 %command%` (or `MANGOHUD=1 turnip-819 %command%` to monitor FPS and live `3d00000.gpu` clocks).
