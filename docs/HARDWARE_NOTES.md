# Notas técnicas de hardware — LG V60 ThinQ (`timelm` / SM8250)

Resumen de hallazgos críticos durante la puesta a punto para evitar regresiones futuras:

## 1. Pantalla OLED (`sw43103` / `DSI-1`)
- **NUNCA** ejecutar `kscreen-doctor output.DSI-1.disable`: el controlador MDSS/DSI queda atascado con `enc35 intf1 ctl start interrupt wait failed` hasta reiniciar el teléfono.
- Para apagar el panel al usar salida externa por HDMI/DP (`v60-hdmi-dock`), bajar el brillo a `0` mediante `/sys/class/backlight/ae94000.dsi.0/brightness` (regla `80-v60-backlight.rules`).

## 2. Cargador USB-C PD (`PM8150B` SMB5), Fuel Gauge (`qcom_fg`) y Gestión Térmica
- `USBIN_ADAPTER_ALLOW_CFG` (`0x360`): el rango continuo `5V–12V` es **`0x0c`** (12), no `0x0b` (que provoca disparos de subtensión `USBIN_UV` al operar en 5V).
- Modo de alta corriente (`SW_OVERRIDE_HC_MODE` para `> 500 mA`): requiere `USBIN_ICL_OPTIONS` (`USBIN_MODE_CHG_BIT | USB51_MODE_BIT`), `ICL_OVERRIDE_AFTER_APSD_BIT = 1` y **`CMD_ICL_OVERRIDE = 0`** (`ICL_OVERRIDE_BIT = 0`). Poner `CMD_ICL_OVERRIDE = 1` fuerza el modo legacy de 500 mA (`SW_OVERRIDE_USB51_MODE`).
- Al desconectar el cable, se debe restablecer el límite seguro de `500 mA` para evitar caídas instantáneas de VBUS al reconectar.
- `qcom_pm8150b_charger.c` se suscribe a las notificaciones `tcpm-source-psy-*` para aplicar los contratos USB-PD (`5V` hasta `2.0 A`, `9V` hasta `2.5 A`) y no mapear `INHIBIT_CHARGE` como `Full`.
- `qcom_fg.c` expone `CHARGE_FULL`, `CHARGE_NOW` y `ENERGY_FULL_DESIGN` para que `upower` calcule consumo real en vatios y tiempo restante.
- **`DCIN` y carga inalámbrica Qi (`IDT P9222` en `&i2c4` `@0x61`)**: `qcom_pm8150b_charger.c` desactiva `DCIN_SUSPEND_BIT` en `DCIN_CMD_IL` (`0x440`) al inicializar, y el controlador mainline [`idtp9222_charger.c`](../kernel/drivers/power/supply/idtp9222_charger.c) expone `/sys/class/power_supply/wireless` usando `detached-gpios` (`tlmm 11`), `fault-gpios` (`tlmm 83`), `disable-gpios` (`pm8150b_gpios 2`) y sondeo I2C de un solo intento cuando está en base para evitar errores cuando está fuera del cargador.
- **`v60-thermal-manager.sh`**: nunca debe forzar `2200000` (2.2 A) hacia arriba en `pm8150b-charger/current_max` sobre cargadores estándar, ya que provoca caídas de VBUS y reconexiones cíclicas con TCPM; debe respetar la negociación activa y solo reducir `current_max` si la batería alcanza `>= 38°C` (`1.5 A`) o `>= 41°C` (`0.9 A`).

## 3. Estabilidad Wi-Fi (`ath11k`), Módem PCIe (`SDX55M`) y GPU/Batería
- Una tabla OPP de overclock a `870 MHz` en Adreno 650 genera picos de corriente que disparan corte por bajo voltaje en el PMIC (`OFF:PS_HOLD(UVLO)`) cuando la batería está baja (~20–25%). `v60-power-tune` fija el tope stock en **`587000000` (587 MHz)** (y `v60-perf performance` limita el turbo a `670 MHz`).
- **Termistores externos PMIC (`adc@3100` / `adc-tm@3500`)**: `sm8250-lge-timelm.dts` expone los 5 termistores reales de placa (`skin_therm` `0x4d`, `quiet_therm` `0x4e` en PM8150; `qtm_n_therm` `0x4d`, `qtm_e_therm` `0x4f` en PM8150B; `qtm_w_therm` `0x4f` en PM8150L) mediante `adc-tm@3500` y zonas térmicas pasivas.
- **Wi-Fi y PCIe (`QCA6390` + `SDX55M`)**: activar `pcie_aspm = powersupersave`, `iw power_save on` o `power/control = auto` en PCIe provoca cortes de Wi-Fi (`ath11k_pci`) y fallos `mhi-pci-generic 0002:01:00.0: failed to resume device: -22` / `retraining failed`.
  - Por ello, `&pcie2` declara `vdda-supply` (`vreg_l9a_1p2`), `vddpe-3v3-supply` (`vreg_l11c_3p0`) y `aspm-no-l0s;`, mientras que `v60-power-tune`, `v60-perf` y `60-v60-pcie-pm.rules` mantienen `power/control = "on"` en `0000:*` (Wi-Fi) y `0002:*` (Módem), junto con `wifi.powersave = 2` (`80-v60-wifi-powersave.conf`) e `iw dev ... set power_save off`.
- **Reglas opcionales de DisplayPort/USB hub (`userspace/udev/optional/`)**: mantener `88e8000.phy`, `ae90000.displayport-controller` y todos los hubs USB en `on` de forma permanente aumenta el consumo en reposo (~2.3–3.3 W), por lo que quedan fuera de la base limpia.

## 4. DisplayPort / USB-C a HDMI, Audio DP/Jack y Lápiz Wacom AES
- `&usb_1_qmpphy` necesita `orientation-switch;` en `sm8250-lge-timelm.dts` para evitar `phy initialization timed-out`.
- En `drivers/phy/qualcomm/phy-qcom-qmp-combo.c` se eliminó la doble llamada a `clk_disable_unprepare(qmp->pipe_clk)` en la ruta de timeout.
- En `drivers/gpu/drm/msm/dp/dp_panel.c` se fijó `max_supported_bpp = 24` (8-bit RGB) para compatibilidad estable con adaptadores USB-C a HDMI (`1920x1080@60Hz` / 4K30).
- `v60-hdmi-dock` filtra modos `>= 3840` con `> 31 Hz` (evitando saturar 2 carriles DP), evita reinicios repetitivos de `iio-sensor-proxy` y solo ejecuta `kscreen-doctor` si la rotación de `DSI-1` realmente cambió.
- **Audio DP, Micrófono Headset y Quad DAC (`es9218p.c`)**: `&sound` añade `mm5-dai-link` (`MultiMedia5` → `DISPLAY_PORT_RX`), `HiFi.conf` añade `SectionDevice."HDMI"` (`DP0 Jack`) y `SectionDevice."Headset"` (`AMIC2`/`ADC2`), y `es9218_chip_state_get()` evita sondeos repetitivos e impresiones excesivas en `dmesg` una vez verificada la revisión del chip (`g_ess_rev_check`).
- **Táctil (`sw42902`) y lápiz activo Wacom AES**: `lg-sw42902.c` registra el dispositivo `LG SW42902 Stylus` (`BTN_TOOL_PEN`, `BTN_TOUCH`, `BTN_STYLUS`, `BTN_STYLUS2`, presión `0..4095`, inclinación `ABS_TILT_X/Y`) leyendo la estructura `sw42902_pen_data` cuando `info.pen_cnt != 0`.

## 5. Rotación automática y sensores SLPI
- `iio-sensor-proxy` bloqueaba a `kwin_wayland` corriendo bajo `systemd --user` porque Polkit tenía `allow_any=no`: resuelto con `50-v60-sensor-proxy.rules`.
- `iio-sensor-proxy.service.d/override.conf` + `v60-sensor-kick.service` ordenan el arranque tras `hexagonrpcd.service` para evitar el timeout de 30 s esperando el registro SLPI.
- `/usr/local/bin/v60-autorotate` lee eventos en tiempo real vía `monitor-sensor --accel` con antirrebote (`0.65 s`) en lugar de hacer polling con `busctl`, pausa con pantalla apagada y está conectado al botón de barra superior (`v60-autorotate-ctl`).

## 6. Almacenamiento UFS, I/O y microSD
- `initramfs` arranca buscando primero `LABEL=mobian_root` y `/dev/sda28` (UFS interno).
- `/etc/fstab` en el sistema debe apuntar por `UUID` a `/dev/sda28` (nunca dejar `LABEL=nuraos` de la microSD) para poder extraer o formatear la microSD libremente.
- No forzar `write through` en `/sys/block/sda/queue/write_cache` (`60-ufs-writethrough.rules` eliminada): el modo `write back` nativo junto con `sysctl.d/99-v60-flush.conf` (`swappiness = 40`, `vfs_cache_pressure = 50`, `dirty_writeback_centisecs = 500`) evita tirones y sobrecarga de I/O.

## 7. Switches Hall (Dual Screen) y Cámaras
- **Switches Hall / Dual Screen (`gpio-keys-cover`)**: declarados en `sm8250-lge-timelm.dts` con entradas `EV_SW` estándar (`SW_LID` GPIO 126, `SW_TABLET_MODE` GPIO 134, `SW_DOCK` GPIO 121) y pull-ups internos (`1` = reposo abierto/desacoplado).
- **Cámara gran angular trasera (`s5k3m5`)**: operativa sobre `&cci0_i2c1` (`@0x10`) + `camss` (`4208x3120` @ 30.00 fps verificados con `libcamera` / `cam` en Adreno `FD650`).
- **Cámara trasera principal (`s5kgw1`) y frontal (`s5k3j1`)**: [`s5kgw1.c`](../kernel/drivers/media/i2c/s5kgw1.c) (`&cci0_i2c0` `@0x3d`, MIPI C-PHY 3 tríos `1248000000`, 3 modos Bayer con `vts_def` a 30 fps / 33.3 ms de exposición por defecto para evitar visores oscuros en interiores: `4624x3468@30`, `4624x2600@30/60`, `2320x1304@30/120`, pixel rate `1920000000`, ganancia `1..16 << 5` compatible con SoftISP genérico, `pm8150l_gpios 3` + `vreg_l1c_1p8`) y [`s5k3j1.c`](../kernel/drivers/media/i2c/s5k3j1.c) (`&cci1_i2c0` `@0x2d`, MIPI D-PHY 4 carriles `905600000`, modos `3648x2736@30` y `3648x2052@30`, `rotation = <90>` orientado derecho como `qcom,cam-sensor4` del DTS stock, pixel rate `806400000`, ganancia `1..16 << 5`, `pm8150b_gpios 1` + `vreg_l5c_1p8`). *(Nota: los modos 64 MP / 8K de `s5kgw1` usan Quad-Bayer no lineal `remosaic` propietario y superan `CAMSS_FRAME_MAX_WIDTH = 8191`, y el 4.º sensor 3D ToF `irs2381c` tampoco cuenta con driver abierto mainline).*
- **Autofoco VCM (`lc898219xi` + `dw9800`), OIS Hardware (`lc898124ep3`) y Flash V4L2 (`pm8150l_flash`)**: `lc898217xc.c` añade `onnn,lc898219xi` (`&cci0_i2c0` `@0x72`, descarga EEPROM `0xe0=0x01`, rango 10-bit `0..1023`, `vreg_cam_rear_n_afvdd` en `pm8150l_gpios 11` + `vreg_l1c_1p8`); `s5kgw1.c` alimenta `vmvdd` (`vreg_cam_rear_n_mvdd`, `pm8150l_gpios 8`) + `vaf` y activa por CCI el estabilizador óptico hardware `lc898124ep3` (`@0x3e`, modo `0xf100=0x00` + servo `0xf012=1`) durante streaming, además de enlazar `flash-leds = <&led_flash_0>` (`CONFIG_V4L2_FLASH_LED_CLASS=y`). La frontal usa `dongwoon,dw9807-vcm` (`&cci1_i2c0` `@0x0c`, compatible `dw9800` alimentado por `vdd_hap_boost` en `pm8150b_gpios 5`), parcheado en `dw9807-vcm.c` para no envenenar `pm_runtime` ante un timeout transitorio de CCI y respetar el retardo de despertar de `1–1.5 ms`.
- **Calibración `libcamera` SoftISP (`userspace/libcamera/ipa/simple/`)**: archivos `s5kgw1.yaml`, `s5k3m5.yaml` y `s5k3j1.yaml` con `BlackLevel: blackLevel: 4096` (equivalente a `64` en RAW 10-bit), `Awb`, matrices de corrección de color 3x3 (`Ccm` multi-CCT `2975K / 3900K / 5800K` extraídas de los binarios Chromatix de fábrica), `Adjust` y `Agc`.
- **Reloj de temporización CSIPHY para C-PHY (`camss-csiphy.c`)**: en `csiphy_set_clock_rates()`, `csiphy%d_timer` (`300 MHz` fijos en SM8250) no debe compararse contra `link_freq / 4` (que da `312 MHz` + margen para `1.248 Gsps`), sino seleccionar su tasa máxima de timer mientras `csiphy%d` (`400 MHz`) valida el enlace. *(Nota: ejecutar `cam` como usuario normal usa `/dev/udmabuf`; bajo `root` `libcamera` intenta `/dev/dma_heap/reserved` y agota CMA).*
