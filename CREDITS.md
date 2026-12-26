# Créditos, Fuentes y Atribuciones

Este proyecto integra, adapta y construye sobre el trabajo de múltiples proyectos de código abierto y comunidades de Linux móvil. Agradecemos y reconocemos expresamente a los autores y proyectos originales:

## 1. Kernel Linux Mainline y Qualcomm SM8250
- **The Linux Kernel & Qualcomm/Linaro Mainline Contributors** (GPL-2.0): subsistemas `msm` DRM/Freedreno, `qcom-camss`, `q6dsp`/`ASoC`, `mhi`/`mhi-sahara`, `ath11k`, `qcom-spmi`, `ufs-qcom` y soporte base de Snapdragon 865 (`sm8250`).
- **omnipha — `linux-qualcomm-sm8250`** (<https://github.com/omnipha/linux-qualcomm-sm8250>, commit base `ca4cf2a27f8b83ac58292521d30d7b215a1e04f5`): árbol de kernel Linux 7.2 SM8250 sobre el que se aplican los parches de `timelm`.
- **LG Electronics Open Source Release (GPL-2.0)** — código fuente oficial del kernel stock del **LG V60 ThinQ 5G (`LM-V600TM` / `timelm` / `kona`)**: utilizado como referencia técnica y base GPLv2 para portar/adaptar a Linux 7.2 Mainline los controladores de hardware específicos del equipo:
  - `es9218p` (ESS Sabre Quad DAC ES9218P / ES9219C)
  - `radio-rtc6226` (sintonizador FM Richwave RTC6226)
  - `lg-sw42902` (pantalla táctil y lápiz activo Wacom AES)
  - `panel-lg-sw43103` (panel OLED DSC 1080×2460)
  - `dw7800-haptics` (actuador lineal Dongwoon DW7800)
  - `idtp9222_charger` (receptor de carga inalámbrica Qi IDT P9222)
  - Secuencias de registros/modos e inicialización OIS (`lc898124ep3`) de los sensores Samsung `s5kgw1`, `s5k3m5` y `s5k3j1`, además de tablas de Device Tree y calibración ALSA.

## 2. Sistema Base, Entorno Gráfico y Middleware Linux Móvil
- **Mobian Project & Debian Project** (<https://mobian.org/>, <https://www.debian.org/>): distribución base `arm64`, infraestructura de paquetes y soporte móvil.
- **KDE & Plasma Mobile 6** (<https://plasma-mobile.org/>): compositor `kwin_wayland`, shell móvil, `plasma-nm`, `plasma-keyboard` y `kscreen-doctor`.
- **linux-msm** (<https://github.com/linux-msm>):
  - **`hexagonrpc` / `hexagonrpcd`** (commit base `3702396f3ef64a9e56af3aabc4d926f7007dd7ea`) para el puente SLPI de sensores.
  - **`pd-mapper`**, **`qrtr`** y utilidades de integración Qualcomm DSP/Módem.
- **freedesktop.org / `iio-sensor-proxy` & `libssc`**: soporte de sensores Qualcomm SSC/SLPI y rotación nativa.
- **PipeWire, WirePlumber & ALSA Project (UCM2)** (<https://pipewire.org/>): enrutamiento de audio Hi-Res, filtros DSP de altavoces y conmutación automática Bluetooth/USB/3.5mm/HDMI.
- **libcamera** (<https://libcamera.org/>): pipeline `simple` y Software ISP (`ipa_softisp` GPU/CPU) para los 3 sensores de cámara.
- **ModemManager & `libqmi` / `libmbim`**: gestión del módem 5G Qualcomm SDX55M sobre QRTR/MHI.

## 3. Gráficos Vulkan y Módulo Opcional de Gaming ARM64
- **Mesa 3D / Freedreno & Turnip Team** (<https://mesa3d.org/>): driver Vulkan open-source **Turnip** para GPU Qualcomm Adreno 650 (`a6xx_gen3`) y Zink.
- **Comunidad Mesa Turnip (perfil v819)**: referencia de ajustes de descriptores `UpdateAfterBind` y parámetros `a6xx_gen3` adaptados a Mesa Mainline en [`userspace/turnip-v819/`](userspace/turnip-v819/).
- **Valve Steam ARM64 / Gamescope / Proton-CachyOS**: entorno de juegos integrado mediante [`scripts/install-v60-steamdeck.sh`](scripts/install-v60-steamdeck.sh) y [`scripts/install-v60-fsr-hub.sh`](scripts/install-v60-fsr-hub.sh) (en sustitución de Armada Gaming).
- **FEX-Emu** (<https://fex-emu.com/>), **Box64** (ptitSeb, <https://github.com/ptitSeb/box64>), **Proton / CachyOS Proton**, **DXVK**, **VKD3D-Proton**, **MangoHud** y **Waydroid**.

## 4. Arranque, Initramfs y Herramientas
- **BusyBox**, **Android `mkbootimg` / `avbtool`** y **TWRP**.

---

## Aviso sobre Blobs Propietarios y Licencias
- Este repositorio **no distribuye** firmware propietario de Qualcomm/LG ni archivos personales del dispositivo (`IMEI`, `EFS`, `persist`, números de serie o cuentas). Los scripts (`extract-stock-firmware.sh`, `link-drivers.sh`) extraen dichos blobs localmente en **modo solo lectura** desde las particiones de fábrica del propio dispositivo del usuario.
- Todo código del kernel y parches derivados mantienen su licencia original **GPL-2.0**.
- Si consideras que falta alguna atribución o enlace a un proyecto/autor específico, abre un *issue* o *pull request* y se añadirá de inmediato.
