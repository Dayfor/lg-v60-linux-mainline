# Mesa Turnip Custom Build (Perfil v819) — LG V60 ThinQ (SM8250)

Compilación personalizada de **Mesa Turnip** enlazada nativamente al subsistema DRM/KMS **`msm`** del kernel Linux 7.2 Mainline para la GPU **Adreno 650 (`a6xx_gen3`)** y CPU **Qualcomm Snapdragon 865 / Kryo 585 (`Cortex-A77`)**.

## Optimizaciones incluidas (`patch_v819.py`)
1. **Compilador de shaders `ir3`**: `MAX_OPT_ROUNDS` ajustado a `3` para reducir micro-tirones (*shader compilation stuttering*) en tiempo real.
2. **Descriptores dinámicos Vulkan (`tu_device.cc`)**: Límites `UpdateAfterBind` ampliados a `1048576` para compatibilidad óptima con DXVK 2.x y VKD3D.
3. **Hardware Adreno 650 (`freedreno_devices.py` / `a6xx_gen3`)**:
   - `has_8bpp_ubwc = True` (compresión de ancho de banda UBWC de 8 bits activada).
   - `lrz_track_quirk = False` (seguimiento direccional de Low Resolution Z-buffer sin invalidaciones innecesarias).
   - `instr_cache_size = 128` (caché de instrucciones completo de los Shader Processors).

## Compilación cruzada desde PC (Debian `forky` / Distrobox)
```bash
./build-pc.sh
```
Genera `~/turnip-v60-pc/turnip-v60-819.tar.gz`.

## Instalación en el LG V60 (Mobian)
```bash
./install.sh ~/turnip-v60-819.tar.gz
```

## Uso
- **Terminal / Emuladores:** `turnip-819 <aplicacion>`
- **Steam (Opciones de lanzamiento):** `turnip-819 %command%` (o `MANGOHUD=1 turnip-819 %command%` para ver FPS y MHz reales de `3d00000.gpu`).
