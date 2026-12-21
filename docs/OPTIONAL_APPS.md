# Mejoras Opcionales y Pack V60 (`install-v60-apps.sh`)

Estas herramientas son **módulos opcionales** sobre la instalación base limpia de **Mobian + Plasma Mobile 6** (`scripts/install-userspace.sh --core-only`). Puedes instalar únicamente las que necesites o desinstalarlas en cualquier momento sin afectar el arranque ni los controladores base del LG V60 ThinQ 5G.

<<<<<<< HEAD
Las 6 aplicaciones gráficas comparten soporte multiidioma automático conectado al idioma del sistema mediante `userspace/lib/python/v60_i18n.py` (`es` / `en`).
=======
Las 5 aplicaciones gráficas comparten soporte multiidioma automático conectado al idioma del sistema mediante `userspace/lib/python/v60_i18n.py` (`es` / `en`).
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6

---

## Requisitos APT recomendados según módulo
<<<<<<< HEAD
- **Apps gráficas V60 (`apps`):** `userspace/apt/packages-apps.txt` (`python3-pyqt6`, `gir1.2-gtk-4.0`, `gir1.2-gtklayershell-0.1`, `libgtk-layer-shell0`, `python3-gi-cairo`, `gstreamer1.0-libcamera`, `libcamera-ipa`, `v4l-utils`, `hunspell-es`, `ydotool`, `wlrctl`, `qmlkonsole`)
=======
- **Apps gráficas V60 (`apps`):** `userspace/apt/packages-apps.txt` (`python3-pyqt6`, `gir1.2-gtklayershell-0.1`, `ydotool`, `wlrctl`, `qmlkonsole`)
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
- **Gaming / Waydroid (`gaming`):** `userspace/apt/packages-gaming.txt` (`box64`, `libc6:armhf`, `binfmt-support`, `mangohud`, `vulkan-tools`, `waydroid`, `build-essential`)

```bash
# Ejemplo: instalar dependencias para las apps opcionales V60
grep -vE '^\s*#|^\s*$' userspace/apt/packages-apps.txt | sudo xargs -r apt install -y
```

---

## Instalación rápida

### Ver módulos, packs y estado instalado actual
```bash
./scripts/install-v60-apps.sh --list
```

### Instalar el pack completo de apps gráficas V60 (`apps`)
Incluye **Monitor V60**, **Cámara Pro V60**, **Navegación V60 (barra 4 botones)**, **Gestor de Apps V60**, **Modo Ratón V60** y **V60 Hub Flotante**:
```bash
sudo ./scripts/install-v60-apps.sh --pack apps
```

### Instalar módulos individuales o combinados
```bash
# Ejemplo: solo Modo Ratón y Hub Flotante
sudo ./scripts/install-v60-apps.sh mouse float-hub

# Ejemplo: solo Monitor V60 (alias: telemetry o monitor)
sudo ./scripts/install-v60-apps.sh telemetry

# Ejemplo: utilidades Gaming (wrapper Steam, Turnip, Box64, ZRAM 1.5x, swapfile)
sudo ./scripts/install-v60-apps.sh gaming

# Ejemplo: teclado virtual español personalizado (es_ES)
sudo ./scripts/install-v60-apps.sh es-keyboard
```

### Menú interactivo
```bash
sudo ./scripts/install-v60-apps.sh
```

### Simular sin modificar el sistema / Desinstalar
```bash
./scripts/install-v60-apps.sh --dry-run --pack apps
sudo ./scripts/install-v60-apps.sh --remove float-hub
```

---

## Catálogo de módulos y packs

| Módulo | Qué instala | Descripción |
|---|---|---|
| **`telemetry`** (`monitor`) | `v60-telemetry.py`, `v60-telemetry.desktop`, `v60_i18n.py` | Monitor de CPU/GPU/RAM/batería/USB-C/temperaturas/red/procesos en tiempo real bajo demanda. |
| **`camera`** | `v60-camera.py`, `v60-camera.desktop`, `v60_i18n.py` | Cámara Pro nativa GTK4: 3 lentes, resoluciones multi-modo, foco VCM manual `0..1023`, ISO/exposición, Flash/Linterna, micro Estándar/ASMR y MP4 H.264 hardware (`v4l2h264enc` Venus). |
| **`nav`** | `v60-nav-config.py`, `v60-nav-back`, `v60-nav-backd.py`, `v60-nav-back.service`, `NavigationPanel.qml`, `Constants.qml`, `Panel.qml`, `AppLaunch.qml`, `ydotoold.service` | Barra Android de 4 botones (rotación lateral en horizontal, ventanas respetan altura), reglas Atrás por app y háptica. |
| **`app-manager`** | `v60-app-manager.py`, `v60-phoc-ctl`, `v60-phoc-exec`, `v60-phoc-fitd.py`, `v60_phoc_common.py`, `v60-phoc-fit.service`, `v60-app-manager.desktop`, `v60_i18n.py` | Control de RAM/procesos, cachés, permisos Flatpak, delegación de juegos y compactador real por ventana (`kwinrulesrc` + escala interna por app `0.68x`). |
| **`mouse`** | `mouse_touch.py`, `v60-mouse-ctl`, `v60-mouse-config.py`, `v60-mouse.service`, `50-mouse-touch.rules`, `v60-mouse.desktop`, QuickSetting `v60mouse` | Ratón táctil global consciente de rotación (QuickSettings o botón Asistente) + app de perfiles y gestos. |
| **`float-hub`** | `v60_hub_common.py`, `v60-float-hubd.py`, `v60-float-hub.py`, `v60-float-hub-ctl`, `v60-float-hub.service`, `v60-float-hub.desktop`, QuickSetting `v60hub` | Mando virtual Xbox 360 + Teclado/Ratón multitáctil en overlay `GtkLayerShell` + menú de mando, teclado PC y monitor en vivo. |
<<<<<<< HEAD
| **`autorotate-dock`** | QuickSetting `v60scale`, `v60-sensor-dock`, reglas `udev/optional/*` (rotación gestionada nativamente por KWin/Plasma Mobile) | Reinstala o desinstala las opciones extra de escala rápida y alimentación fija DisplayPort/USB-hub sin tocar los binarios base. |
=======
| **`autorotate-dock`** | `v60-autorotate*`, `v60-hdmi-dock`, `v60-dp-mode`, `v60-scale`, `v60-perf`, `v60-waydroid-sync`, reglas `udev/optional/*`, QuickSetting `v60scale` | Reinstala o desinstala las utilidades de rotación SLPI, escala rápida y salida DisplayPort/HDMI dock. |
>>>>>>> 04722455374095fe3c623deae3d1b0bcf74900c6
| **`gaming`** | `steam` wrapper, `steam*.desktop`, `fex-steam.desktop`, `steam_filedialog_fix.c`, `turnip-gaming.sh`, `turnip-v819/` (`turnip-819`), `xbox-sdl2.sh`, `box64`, `99-steam.conf`, `/swapfile-ufs` | Entorno opcional para Steam ARM64/FEX y mandos Xbox sin ensuciar instalaciones limpias. |
| **`es-keyboard`** | `90-plasma-keyboard.conf`, `org.kde.plasma.keyboard.desktop`, layout `es_ES` | Teclado virtual español personalizado para Plasma Keyboard. |

### Packs predefinidos
- **`apps`**: `telemetry + camera + nav + app-manager + mouse + float-hub`
- **`essentials`**: `telemetry + nav + app-manager`
- **`touch`**: `mouse + float-hub`
- **`all`**: `apps + autorotate-dock`

> Nota: `scripts/install-userspace.sh --core-only` deja únicamente la base hardware limpia de Mobian + LG V60 y no instala ninguno de estos módulos opcionales hasta que lo indiques explícitamente.
