# Notas técnicas de hardware — LG V60 ThinQ (`timelm` / SM8250)

Resumen de hallazgos críticos durante la puesta a punto para evitar regresiones futuras:

## 1. Pantalla OLED (`sw43103` / `DSI-1`)
- **NUNCA** ejecutar `kscreen-doctor output.DSI-1.disable`: el controlador MDSS/DSI queda atascado con `enc35 intf1 ctl start interrupt wait failed` hasta reiniciar el teléfono.
- Para apagar el panel al usar salida externa por HDMI/DP (`v60-hdmi-dock`), bajar el brillo a `0` mediante `/sys/class/backlight/ae94000.dsi.0/brightness` (regla `80-v60-backlight.rules`).

## 2. Cargador USB-C PD (`PM8150B` SMB5) y Fuel Gauge (`qcom_fg`)
- `USBIN_ADAPTER_ALLOW_CFG` (`0x360`): el rango continuo `5V–12V` es **`0x0c`** (12), no `0x0b` (que provoca disparos de subtensión `USBIN_UV` al operar en 5V).
- Modo de alta corriente (`SW_OVERRIDE_HC_MODE` para `> 500 mA`): requiere `USBIN_ICL_OPTIONS` (`USBIN_MODE_CHG_BIT | USB51_MODE_BIT`), `ICL_OVERRIDE_AFTER_APSD_BIT = 1` y **`CMD_ICL_OVERRIDE = 0`** (`ICL_OVERRIDE_BIT = 0`). Poner `CMD_ICL_OVERRIDE = 1` fuerza el modo legacy de 500 mA (`SW_OVERRIDE_USB51_MODE`).
- Al desconectar el cable, se debe restablecer el límite seguro de `500 mA` para evitar caídas instantáneas de VBUS al reconectar.
- `qcom_pm8150b_charger.c` se suscribe a las notificaciones `tcpm-source-psy-*` para aplicar los contratos USB-PD (`5V` hasta `2.0 A`, `9V` hasta `2.5 A`) y no mapear `INHIBIT_CHARGE` como `Full`.
- `qcom_fg.c` expone `CHARGE_FULL`, `CHARGE_NOW` y `ENERGY_FULL_DESIGN` para que `upower` calcule consumo real en vatios y tiempo restante.

## 3. Estabilidad eléctrica (Steam / GPU) y consumo
- Una tabla OPP de overclock a `870 MHz` en Adreno 650 genera picos de corriente que disparan corte por bajo voltaje en el PMIC (`OFF:PS_HOLD(UVLO)`) cuando la batería está baja (~20–25%).
- `/usr/local/sbin/v60-power-tune` fija `/sys/class/devfreq/3d00000.gpu/max_freq` a la frecuencia stock **`587000000` (587 MHz)**, aplica `pcie_aspm = powersupersave`, `power/control = auto` en PCIe (permitiendo al módem `SDX55M` pasar a estado M3 suspendido), activa `power_save` en Wi-Fi (`80-v60-wifi-powersave.conf`) y bloquea `nfc0` por software.
- La unidad `v60-power-tune.service` usa `After=local-fs.target` (no `After=multi-user.target`, que generaba ciclo de espera al arrancar).

## 4. DisplayPort / USB-C a HDMI
- `&usb_1_qmpphy` necesita `orientation-switch;` en `sm8250-lge-timelm.dts` para evitar `phy initialization timed-out`.
- En `drivers/phy/qualcomm/phy-qcom-qmp-combo.c` se eliminó la doble llamada a `clk_disable_unprepare(qmp->pipe_clk)` en la ruta de timeout.
- En `drivers/gpu/drm/msm/dp/dp_panel.c` se fijó `max_supported_bpp = 24` (8-bit RGB) para compatibilidad estable con adaptadores USB-C a HDMI (`1920x1080@60Hz` / 4K30).

## 5. Rotación automática y sensores SLPI
- `iio-sensor-proxy` bloqueaba a `kwin_wayland` corriendo bajo `systemd --user` porque Polkit tenía `allow_any=no`: resuelto con `50-v60-sensor-proxy.rules`.
- `iio-sensor-proxy.service.d/override.conf` + `v60-sensor-kick.service` ordenan el arranque tras `hexagonrpcd.service` para evitar el timeout de 30 s esperando el registro SLPI.
- `/usr/local/bin/v60-autorotate` aplica la rotación mediante `kscreen-doctor`, pausa `monitor-sensor` con pantalla apagada y está conectado al botón de barra superior (`v60-autorotate-ctl`).

## 6. Almacenamiento raíz interno vs microSD
- `initramfs` arranca buscando primero `LABEL=mobian_root` y `/dev/sda28` (UFS interno).
- `/etc/fstab` en el sistema debe apuntar por `UUID` a `/dev/sda28` (nunca dejar `LABEL=nuraos` de la microSD) para poder extraer o formatear la microSD libremente.
