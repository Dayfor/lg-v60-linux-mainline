# Optional Modules & V60 App Pack (`install-v60-apps.sh`)

These tools are **optional modules** layered on top of a clean **Mobian + Plasma Mobile 6** base install (`scripts/install-userspace.sh --core-only`). You can install all of them, choose them one by one, or uninstall/remove them anytime without affecting boot or base LG V60 hardware drivers.

They can also be installed and removed graphically from the **V60 First-Boot Setup Wizard** (`v60-first-boot-wizard.py --force`). All GUI apps share automatic system-language detection via `userspace/lib/python/v60_i18n.py` (`es` / `en`).

---

## Recommended APT Dependencies by Module
- **V60 GUI apps (`apps`):** `userspace/apt/packages-apps.txt` (`python3-pyqt6`, `gir1.2-gtk-4.0`, `gir1.2-gtklayershell-0.1`, `libgtk-layer-shell0`, `python3-gi-cairo`, `gstreamer1.0-libcamera`, `libcamera-ipa`, `v4l-utils`, `hunspell-es`, `ydotool`, `wlrctl`, `qmlkonsole`)
- **Gaming / Waydroid (`gaming`):** `userspace/apt/packages-gaming.txt` (`box64`, `libc6:armhf`, `binfmt-support`, `mangohud`, `vulkan-tools`, `waydroid`, `build-essential`)

```bash
# Example: install dependencies for V60 optional apps
grep -vE '^\s*#|^\s*$' userspace/apt/packages-apps.txt | sudo xargs -r apt install -y
```

---

## Quick Usage

### List modules, packs, and current install status
```bash
./scripts/install-v60-apps.sh --list
```

### Interactive menu (install all, one by one, or uninstall)
```bash
sudo ./scripts/install-v60-apps.sh
```

### Install packs or individual modules
```bash
sudo ./scripts/install-v60-apps.sh --pack apps           # all 6 core GUI apps
sudo ./scripts/install-v60-apps.sh --pack all            # apps + autorotate-dock
sudo ./scripts/install-v60-apps.sh mouse float-hub       # specific modules
sudo ./scripts/install-v60-apps.sh telemetry             # monitor only (alias: monitor)
sudo ./scripts/install-v60-apps.sh gaming                # Steam ARM64 + Steam Deck mode + FSR Hub
sudo ./scripts/install-v60-apps.sh es-keyboard           # Spanish Plasma Keyboard layout
```

### Dry-run / Uninstall
```bash
./scripts/install-v60-apps.sh --dry-run --pack apps
sudo ./scripts/install-v60-apps.sh --remove camera gaming
sudo ./scripts/install-v60-apps.sh --remove all gaming es-keyboard
```

---

## Module Catalog

| Module | Installs | Description |
|---|---|---|
| **`telemetry`** (`monitor`) | `v60-telemetry.py`, `v60-telemetry.desktop`, `v60_i18n.py` | On-demand live monitor for CPU, GPU, RAM, battery, USB-C, thermals, network, and processes. |
| **`camera`** | `v60-camera.py`, `v60-camera.desktop`, `v60_i18n.py` | Native GTK4 Pro Camera: 3 lenses, multi-mode resolutions, manual VCM focus `0..1023`, ISO/exposure, Flash/Torch, Standard/ASMR mic, and Venus H.264 MP4 recording. |
| **`nav`** | `v60-nav-config.py`, `v60-nav-back`, `v60-nav-backd.py`, `v60-nav-back.service`, `NavigationPanel.qml`, `Panel.qml`, `AppLaunch.qml`, `ydotoold.service` | Android-style 4-button navigation bar (with optional fixed-edge landscape mode), per-app Back rules, and haptic feedback. |
| **`app-manager`** | `v60-app-manager.py`, `v60-phoc-ctl`, `v60-phoc-exec`, `v60-phoc-fitd.py`, `v60_phoc_common.py`, `v60-phoc-fit.service`, `v60-app-manager.desktop`, `v60_i18n.py` | RAM/process manager, cache cleanup, Flatpak permissions, game launcher delegation, and per-window compacting (`kwinrulesrc` + per-app scale). |
| **`mouse`** | `mouse_touch.py`, `v60-mouse-ctl`, `v60-mouse-config.py`, `v60-mouse.service`, `50-mouse-touch.rules`, `v60-mouse.desktop`, QuickSetting `v60mouse` | Rotation-aware global touch mouse (`uinput`) with QuickSettings toggle and profile/gesture configurator. |
| **`float-hub`** | `v60_hub_common.py`, `v60-float-hubd.py`, `v60-float-hub.py`, `v60-float-hub-ctl`, `v60-float-hub.service`, `v60-float-hub.desktop`, QuickSetting `v60hub` | Virtual Xbox 360 gamepad + multitouch keyboard/mouse overlay (`GtkLayerShell`), live HUD, and FSR tab. |
| **`autorotate-dock`** | `v60-display-ctl.py`, `v60-display-ctl.desktop`, QuickSetting `v60scale`, `v60-sensor-dock`, `udev/optional/*` | DisplayPort/HDMI control app, quick display scale toggle, and optional DP/USB-hub power rules (rotation is native in KWin/Plasma Mobile). |
| **`gaming`** | `v60-steam` / `v60-gamemode-session` (`scripts/install-v60-steamdeck.sh`), `v60-fsr-hub` (`scripts/install-v60-fsr-hub.sh`), `xbox-sdl2.sh`, `99-xbox-controller.rules`, `99-steam.conf`, `/swapfile-ufs` | Optional unified gaming stack with official Steam ARM64 + Steam Deck DRM mode + FSR Hub + Xbox/hidraw rules. |
| **`es-keyboard`** | `90-plasma-keyboard.conf`, `org.kde.plasma.keyboard.desktop`, `es_ES` layout | Custom Spanish virtual keyboard layout for Plasma Keyboard. |

### Preset Packs
- **`apps`**: `telemetry + camera + nav + app-manager + mouse + float-hub`
- **`essentials`**: `telemetry + nav + app-manager`
- **`touch`**: `mouse + float-hub`
- **`all`**: `apps + autorotate-dock`

> Note: `scripts/install-userspace.sh --core-only` installs only the clean Mobian + LG V60 hardware base and leaves optional modules uninstalled until you select them.
