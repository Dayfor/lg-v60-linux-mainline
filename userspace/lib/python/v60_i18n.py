"""Shared system-linked localization (Spanish / English) for LG V60 desktop utilities."""

import configparser
import locale
import os

_CACHED_LANG = None


def _norm_lang(val: str):
    if not val:
        return None
    for part in str(val).replace(",", ":").split(":"):
        p = part.strip().lower()
        if not p or p in ("c", "c.utf-8", "posix"):
            continue
        code = p.split(".")[0].split("@")[0].split("_")[0].split("-")[0]
        if code == "es":
            return "es"
        if code:
            return "en"
    return None


def detect_lang(refresh: bool = False) -> str:
    """Detect active system language from V60_LANG, Plasma locale config, and POSIX env."""
    global _CACHED_LANG
    if _CACHED_LANG is not None and not refresh:
        return _CACHED_LANG

    env_override = os.environ.get("V60_LANG", "").strip()
    if env_override:
        _CACHED_LANG = _norm_lang(env_override) or "en"
        return _CACHED_LANG

    plasma_rc = os.path.expanduser("~/.config/plasma-localerc")
    if os.path.exists(plasma_rc):
        cp = configparser.ConfigParser(interpolation=None)
        try:
            cp.read(plasma_rc, encoding="utf-8")
            for sec, key in (("Translations", "LANGUAGE"), ("Formats", "LANG"), ("Formats", "LC_MESSAGES")):
                if cp.has_option(sec, key):
                    lang = _norm_lang(cp.get(sec, key))
                    if lang:
                        _CACHED_LANG = lang
                        return _CACHED_LANG
        except Exception:
            pass

    for var in ("LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"):
        lang = _norm_lang(os.environ.get(var, ""))
        if lang:
            _CACHED_LANG = lang
            return _CACHED_LANG

    try:
        loc, _ = locale.getlocale()
        lang = _norm_lang(loc or "")
        if lang:
            _CACHED_LANG = lang
            return _CACHED_LANG
    except Exception:
        pass

    _CACHED_LANG = "en"
    return _CACHED_LANG


def get_lang() -> str:
    return detect_lang(refresh=False)


def install_qt_translator(app):
    """Best-effort load of Qt standard translations matching system language."""
    try:
        from PyQt6.QtCore import QLibraryInfo, QLocale, QTranslator
        lang = get_lang()
        t_path = QLibraryInfo.path(QLibraryInfo.LibraryPath.TranslationsPath)
        tr_obj = QTranslator(app)
        if tr_obj.load(QLocale(lang), "qtbase", "_", t_path):
            app.installTranslator(tr_obj)
            return tr_obj
    except Exception:
        pass
    return None


EN_MAP = {
    # --- Shared / Common ---
    "Salir": "Exit",
    "Activo": "Active",
    "Inactivo": "Inactive",
    "● Activo": "● Active",
    "● Inactivo": "● Inactive",
    "● Parcial": "● Partial",
    "● Detenido": "● Stopped",
    "Activado": "Enabled",
    "Desactivado": "Disabled",
    "Activada": "Enabled",
    "Desactivada": "Disabled",
    "Bloqueado": "Blocked",
    "Visible": "Visible",
    "Oculto": "Hidden",
    "Conectado": "Connected",
    "Desconectado": "Disconnected",
    "Disponible": "Available",
    "No detectado": "Not detected",
    "Reiniciar": "Reset",
    "Reiniciar servicio": "Restart service",
    "Restablecer valores": "Reset defaults",
    "Sí": "Yes",
    "No": "No",
    "Aceptar": "OK",
    "Listo. Pulsa Enter...": "Done. Press Enter...",
    "Buscar app, juego o paquete...": "Search app, game or package...",
    "Aplicaciones": "Applications",
    "Juegos": "Games",
    "Sistema": "System",
    "Todos": "All",

    # --- v60-mouse-config.py ---
    "Modo Ratón": "Mouse Mode",
    "Modo Ratón V60": "V60 Mouse Mode",
    "Personalización y control táctil": "Touch customization & control",
    "Control": "Control",
    "Puntero": "Pointer",
    "Gestos": "Gestures",
    "Vertical 0°": "Portrait 0°",
    "Horiz. Izq 90°": "Land. Left 90°",
    "Invertida 180°": "Inverted 180°",
    "Horiz. Der 270°": "Land. Right 270°",
    "Auto": "Auto",
    "Vertical": "Portrait",
    "Horiz. Izq": "Land. Left",
    "Horiz. Der": "Land. Right",
    "180°": "180°",
    "Precisión": "Precision",
    "Movimientos finos y botones pequeños": "Fine movements and small buttons",
    "Equilibrado": "Balanced",
    "Uso diario en pantalla móvil": "Daily mobile screen use",
    "Monitor / DP": "Monitor / DP",
    "Rápido para pantallas grandes": "Fast pointer for external displays",
    "Juegos / Menús": "Games / Menus",
    "Respuesta directa sin arrastre accidental": "Direct response without accidental drag",
    "Control principal": "Main control",
    "Perfiles rápidos": "Quick presets",
    "Zona de prueba táctil": "Touch test pad",
    "Guía rápida de gestos": "Quick gesture guide",
    "Activar Modo Ratón": "Enable Mouse Mode",
    "Desactivar Modo Ratón": "Disable Mouse Mode",
    "Panel táctil listo · Botón Asistente también alterna el ratón": "Touchpad ready · Assistant key also toggles mouse",
    "Prueba el movimiento sin activar el ratón global": "Test pointer speed without enabling global mouse",
    "Abrir probador": "Open test pad",
    "Ocultar probador": "Hide test pad",
    "Arrastra aquí para probar velocidad y aceleración": "Drag here to test pointer speed and acceleration",
    "Movimiento {sens:.2f}x · ganancia {gain:.2f}x": "Motion {sens:.2f}x · gain {gain:.2f}x",
    "Toque detectado (Clic izquierdo)": "Tap detected (Left click)",
    "Toque ignorado (clic desactivado)": "Tap ignored (click disabled)",
    "Scroll {direction} · {sf:.1f}x": "Scroll {direction} · {sf:.1f}x",
    "Arriba": "Up",
    "Abajo": "Down",
    "Velocidad y precisión": "Speed & precision",
    "Sensibilidad del puntero": "Pointer sensitivity",
    "Velocidad base del cursor al mover el dedo": "Base cursor speed while dragging finger",
    "Aceleración dinámica": "Dynamic acceleration",
    "Impulso extra al deslizar rápido en pantallas grandes": "Extra boost on fast swipes for large screens",
    "Umbral anti-movimiento": "Jitter threshold",
    "Distancia mínima antes de pasar de toque a movimiento": "Minimum distance before tap becomes movement",
    "Tiempos de respuesta": "Response timings",
    "Tiempo máximo de clic rápido": "Max quick-tap duration",
    "Duración máxima de un toque para contar como clic": "Maximum touch duration to count as click",
    "Mantener para arrastrar": "Hold to drag",
    "Espera con 1 dedo quieto antes de sujetar el clic izquierdo": "Hold delay with 1 finger before latching left button",
    "Retardo al activar desde botón": "Activation delay",
    "Espera breve para evitar toques accidentales al encender": "Brief delay to avoid accidental touches on launch",
    "Orientación de ejes": "Axis orientation",
    "Auto sigue la pantalla DSI-1 en tiempo real (útil fijarlo solo si una app fuerza ejes).": "Auto tracks DSI-1 rotation live (only lock if an app forces axes).",
    "Clics y arrastre": "Clicks & drag",
    "Toque 1 dedo = Clic izquierdo": "1-finger tap = Left click",
    "Tocar brevemente hace clic": "Quick tap triggers left click",
    "Mantener 1 dedo = Arrastrar": "1-finger hold = Drag",
    "Sostiene clic izquierdo para mover ventanas o seleccionar": "Holds left click to drag windows or select text",
    "Toque 2 dedos = Clic derecho": "2-finger tap = Right click",
    "Abre menús contextuales al instante": "Opens context menus immediately",
    "Toque 3 dedos = Clic central": "3-finger tap = Middle click",
    "Útil para abrir enlaces en pestaña nueva": "Useful to open links in a new tab",
    "Scroll con dos dedos": "Two-finger scrolling",
    "Deslizar 2 dedos = Scroll": "2-finger swipe = Scroll",
    "Desplazamiento vertical suave": "Smooth vertical scrolling",
    "Scroll natural (estilo móvil)": "Natural scroll (mobile style)",
    "Deslizar abajo sube el contenido": "Swiping down scrolls content up",
    "Scroll horizontal": "Horizontal scroll",
    "Deslizar de lado con 2 dedos": "Sideways swipe with 2 fingers",
    "Velocidad de scroll": "Scroll speed",
    "Cuánto avanza cada movimiento de 2 dedos": "Distance scrolled per 2-finger swipe",
    "Paso de scroll": "Scroll step",
    "Menor valor = más ticks por centímetro": "Lower value = finer ticks per centimeter",
    "Integración con el sistema": "System integration",
    "Botón Asistente alterna ratón": "Assistant button toggles mouse",
    "Usa la tecla física lateral para activar/desactivar": "Use physical side key to toggle on/off",
    "Vibración háptica al cambiar": "Haptic feedback on toggle",
    "Pulso háptico corto al activar o desactivar": "Short haptic pulse when enabling or disabling",
    "Notificaciones en pantalla": "On-screen notifications",
    "Aviso breve al entrar o salir del modo ratón": "Brief banner when entering or exiting mouse mode",
    "Mantenimiento": "Maintenance",
    "Natural": "Natural",
    "Clásico": "Classic",
    "Sensibilidad {sens:.2f}x  ·  Aceleración {acc}%  ·  Scroll {sf:.1f}x ({nat})  ·  Ejes {rm}": "Sensitivity {sens:.2f}x  ·  Acceleration {acc}%  ·  Scroll {sf:.1f}x ({nat})  ·  Axes {rm}",
    "Perfil aplicado: {pname}": "Preset applied: {pname}",
    "Valores predeterminados restaurados": "Default settings restored",
    "Reiniciando v60-mouse.service...": "Restarting v60-mouse.service...",
    "{touch_name}  ·  Ajustes aplicados en vivo": "{touch_name}  ·  Changes applied live",
    "Avisos visuales sincronizados con tu configuración actual": "Visual indicators synced with your current settings",
    "1 dedo · Puntero y clic": "1 finger · Pointer & click",
    "2 dedos · Clic der. y scroll": "2 fingers · Right click & scroll",
    "3 dedos · Clic central": "3 fingers · Middle click",
    "Botón físico Asistente": "Physical Assistant key",
    "Activa o desactiva el Modo Ratón al instante en cualquier pantalla.": "Instantly toggles Mouse Mode on or off from any screen.",
    "Clic izq. ON": "Left click ON",
    "Solo puntero": "Pointer only",
    "Desliza para mover el puntero; toque rápido hace clic izquierdo.": "Slide to move pointer; quick tap triggers left click.",
    "Desliza para mover el puntero (clic por toque desactivado).": "Slide to move pointer (tap-to-click disabled).",
    "Mantén quieto {hold_ms} ms para sostener el clic izquierdo y arrastrar.": "Hold steady for {hold_ms} ms to latch left click and drag.",
    "Arrastre automático desactivado (actívalo en la pestaña Gestos).": "Auto drag disabled (enable it in the Gestures tab).",
    "Clic + Scroll": "Click + Scroll",
    "Solo clic der.": "Right click only",
    "Solo scroll": "Scroll only",
    "Toque = {click_txt} · Deslizar = {scroll_txt}.": "Tap = {click_txt} · Swipe = {scroll_txt}.",
    "clic derecho": "right click",
    "sin clic": "no click",
    "scroll natural": "natural scroll",
    "scroll clásico": "classic scroll",
    "desactivado": "disabled",
    "Clic central": "Middle click",
    "Toque simultáneo abre enlaces en una pestaña nueva.": "Simultaneous tap opens links in a new tab.",
    "Botón activo": "Key active",
    "Mantener 1 dedo · Arrastrar": "1 finger hold · Drag",
    "Sostiene clic izquierdo para mover ventanas o seleccionar.": "Holds left click to drag windows or select text.",
    "Toque abre menú contextual; deslizar desplaza páginas.": "Tap opens context menu; swipe scrolls pages.",

    # --- v60-nav-config.py ---
    "Navegación V60": "V60 Navigation",
    "Alt + ←  y  XF86Back": "Alt + ←  and  XF86Back",
    "Universal": "Universal",
    "ninguna": "none",
    "Escape": "Escape",
    "Steam, juegos y menús": "Steam, games & menus",
    "Alt + ←": "Alt + ←",
    "Navegadores y archivos": "Browsers & files",
    "XF86Back": "XF86Back",
    "Waydroid y apps Android": "Waydroid & Android apps",
    "Backspace": "Backspace",
    "Retroceso de texto / menú": "Text / menu back",
    "Cerrar App": "Close App",
    "Alt + F4 (cierra ventana)": "Alt + F4 (closes window)",
    "Cambiar App": "Switch App",
    "Alt + Tab (app anterior)": "Alt + Tab (previous app)",
    "Deshacer": "Undo",
    "Ctrl + Z (editores/dibujo)": "Ctrl + Z (editors/drawing)",
    "Bloquear": "Block",
    "Ignorar toque accidental": "Ignore accidental tap",
    "Multitarea": "Recents",
    "Inicio": "Home",
    "Atrás": "Back",
    "Comprobando daemon...": "Checking daemon...",
    "ACCIÓN GLOBAL DEL SISTEMA": "GLOBAL SYSTEM ACTION",
    "REGLAS POR APLICACIÓN": "PER-APP RULES",
    "Mostrar: Todas": "Show: All",
    "Mostrar: Con regla": "Show: With rule",
    "+ Regla manual": "+ Manual rule",
    "VISTA PREVIA EN VIVO DE TU BARRA": "LIVE BAR PREVIEW",
    "4 Botones V60": "4 Buttons V60",
    "Android (◀ ◯ ▣)": "Android (◀ ◯ ▣)",
    "Invertido (▣ ◯ ◀)": "Reversed (▣ ◯ ◀)",
    "ORDEN Y VISIBILIDAD DE BOTONES": "BUTTON ORDER & VISIBILITY",
    "Botón esquina: Rotar pantalla": "Corner button: Rotate screen",
    "Botón esquina: Teclado virtual": "Corner button: Virtual keyboard",
    "COMPORTAMIENTO DEL SISTEMA": "SYSTEM BEHAVIOR",
    "Botones": "Buttons",
    "Ocultar automáticamente": "Auto-hide bar",
    "Forzar botón teclado siempre": "Always show keyboard button",
    "Rotación estilo Android": "Android-style rotation",
    "VIBRACIÓN DEL BOTÓN ATRÁS": "BACK BUTTON HAPTICS",
    "Respuesta háptica": "Haptic feedback",
    "Suave": "Light",
    "Media": "Medium",
    "Fuerte": "Strong",
    "Probar vibración ahora": "Test vibration now",
    "INTEGRACIÓN Y ESTADO EN VIVO": "INTEGRATION & LIVE STATUS",
    "Servicio v60-nav-back": "v60-nav-back service",
    "Socket ydotool": "ydotool socket",
    "Vibrador hfd-service": "hfd-service vibrator",
    "Ventana activa (KWin)": "Active window (KWin)",
    "Regla aplicada": "Applied rule",
    "Probar Atrás en 3s": "Test Back in 3s",
    "PERFILES Y MANTENIMIENTO": "PRESETS & MAINTENANCE",
    "Aplicar reglas recomendadas (Steam, Waydroid, Navegadores)": "Apply recommended rules (Steam, Waydroid, Browsers)",
    "Limpiar todas las reglas personalizadas": "Clear all custom rules",
    "◀\nAtrás": "◀\nBack",
    "⊞\nBarra": "⊞\nBar",
    "⚙\nSistema": "⚙\nSystem",
    "●\nEstado": "●\nStatus",
    "Ventana: {wl} · Regla: {act}": "Window: {wl} · Rule: {act}",
    "En línea (127.0.0.1:18923)": "Online (127.0.0.1:18923)",
    "Sin socket": "No socket",
    "Daemon v60-nav-back detenido": "v60-nav-back daemon stopped",
    "Automático": "Automatic",
    "Siempre": "Always",
    "Activa (lateral en horizontal)": "Active (side bar in landscape)",
    "Cambia de app (3s)...": "Switch app (3s)...",
    "Nueva regla manual": "New manual rule",
    "Escribe el nombre o clase de ventana (ej: steam_app, gamescope, retroarch, waydroid):": "Enter app name or window class (e.g. steam_app, gamescope, retroarch, waydroid):",
    "ACCIÓN PARA: {title}": "ACTION FOR: {title}",
    "Usar acción Global  (Quitar regla propia)": "Use Global action  (Remove custom rule)",
    "Acción Global del Sistema": "Global System Action",
    "Global": "Global",

    # --- v60-app-manager.py ---
    "Gestor de Apps V60": "V60 App Manager",
    "Apps V60": "V60 Apps",
    "RAM libre: --": "Free RAM: --",
    "RAM libre: {avail_gb:.1f} / {tot_gb:.1f} GB": "Free RAM: {avail_gb:.1f} / {tot_gb:.1f} GB",
    "Usada {used_gb:.1f} / {tot_gb:.1f} GB ({pct}%)": "Used {used_gb:.1f} / {tot_gb:.1f} GB ({pct}%)",
    "Usar Global": "Use Global",
    "Universal (Alt+← / Back)": "Universal (Alt+← / Back)",
    "Escape (Juegos / Steam)": "Escape (Games / Steam)",
    "Alt + ← (Navegadores)": "Alt + ← (Browsers)",
    "XF86Back (Android)": "XF86Back (Android)",
    "Cerrar App (Alt+F4)": "Close App (Alt+F4)",
    "Bloquear toque": "Block tap",
    "Gestionado por {launcher}": "Managed by {launcher}",
    "Inactiva · 0.0 MB": "Idle · 0.0 MB",
    "PROCESOS Y CONTROL": "PROCESSES & CONTROL",
    "Abrir app": "Launch app",
    "Cerrar": "Close",
    "Forzar cierre": "Force stop",
    "Congelar CPU": "Freeze CPU",
    "Reanudar CPU": "Resume CPU",
    "GESTIONADA POR {launcher}": "MANAGED BY {launcher}",
    "Esta app es instalada y gestionada por {launcher}, no por el sistema. Puedes abrirla o cerrarla desde aquí, pero su caché, datos, actualizaciones y desinstalación pertenecen a {launcher}.": "This app is installed and managed by {launcher}, not by the system. You can launch or stop it here, while cache, data, updates and uninstall belong to {launcher}.",
    "Gestionar en {launcher}": "Manage in {launcher}",
    "BOTÓN ATRÁS Y REGISTROS": "BACK BUTTON & LOGS",
    "Botón Atrás en esta app": "Back button in this app",
    "Ver logs": "View logs",
    "ALMACENAMIENTO Y DATOS": "STORAGE & DATA",
    "Caché": "Cache",
    "Datos de usuario": "User data",
    "Borrar caché": "Clear cache",
    "Restablecer datos": "Reset data",
    "Abrir carpeta": "Open folder",
    "Respaldar": "Backup",
    "INTEGRACIÓN CON EL SISTEMA": "SYSTEM INTEGRATION",
    "Iniciar al encender (Autostart)": "Run at startup (Autostart)",
    "Permisos Flatpak": "Flatpak permissions",
    "Archivos": "Files",
    "Audio": "Audio",
    "Dispositivos": "Devices",
    "Red": "Network",
    "Paquete APT": "APT package",
    "LOGS Y MANTENIMIENTO": "LOGS & MAINTENANCE",
    "Reparar": "Repair",
    "Protegida": "Protected",
    "Desinstalar": "Uninstall",
    "Congelada": "Frozen",
    "En ejecución": "Running",
    "{state} · {ram_mb:.1f} MB ({n} proc)": "{state} · {ram_mb:.1f} MB ({n} proc)",
    "Sin procesos": "No processes",
    "No hay procesos seguros en ejecución para esta app.": "No safe running processes found for this app.",
    "Sin carpeta": "No folder",
    "Esta app aún no tiene carpeta local.": "This app has no local folder yet.",
    "Sin registros recientes en journalctl --user para '{token}'.": "No recent journalctl --user logs for '{token}'.",
    "Sin datos": "No data",
    "No hay carpetas de datos para respaldar.": "No data folders found to back up.",
    "Respaldo creado": "Backup created",
    "Guardado en:\n{out_tgz}": "Saved to:\n{out_tgz}",
    "Rutas: ": "Paths: ",
    "Caché borrada": "Cache cleared",
    "App detenida y {n} carpeta(s) eliminadas.": "App stopped and {n} cache folder(s) removed.",
    "Se detendrá {name} y se borrarán sus datos y caché. ¿Continuar?": "{name} will be stopped and its data & cache deleted. Continue?",
    "Restablecida": "Reset complete",
    "{n} ruta(s) limpiadas.": "{n} path(s) cleaned.",
    "App Local": "Local App",
    "Es un lanzador local; usa 'Restablecer datos' si falló.": "This is a local launcher; use 'Reset data' if it fails.",
    "¿Desinstalar por completo {name}?": "Completely uninstall {name}?",
    "Sistema · {kind}": "System · {kind}",
    "Inactiva": "Idle",
    "Apps": "Apps",
    "Limpiar": "Clean",
    "Orden: A-Z": "Sort: A-Z",
    "Orden: Activas": "Sort: Active",
    "Orden: Mayor RAM": "Sort: Top RAM",
    "MEMORIA DEL SISTEMA": "SYSTEM MEMORY",
    "LIMPIEZA GLOBAL DE CACHÉS": "GLOBAL CACHE CLEANER",
    "Pulsa para analizar o limpiar cachés reales de usuario.": "Tap to scan or clear real user app caches.",
    "Calcular cachés": "Scan caches",
    "Limpiar todas": "Clean all",
    "RESPALDOS Y ACCESOS": "BACKUPS & FOLDERS",
    "Carpeta: {path}": "Folder: {path}",
    "Abrir carpeta de respaldos": "Open backups folder",
    "{shown} aplicaciones": "{shown} apps",
    "Procesos detectados: {procs} · Apps activas en vista: {active}": "Detected processes: {procs} · Active apps in view: {active}",
    "Detectadas {n} carpetas de caché ({mb:.1f} MB).": "Found {n} cache folders ({mb:.1f} MB).",
    "Sin caché": "No cache",
    "No hay carpetas de caché para limpiar.": "No cache folders to clean.",
    "Limpiar cachés": "Clear caches",
    "Se vaciarán {n} carpetas de caché ({mb:.1f} MB). ¿Continuar?": "{n} cache folders ({mb:.1f} MB) will be emptied. Continue?",
    "Limpieza completada": "Cleanup complete",
    "Limpieza completada: {mb:.1f} MB liberados.": "Cleanup complete: {mb:.1f} MB freed.",
    "Espacio liberado: {mb:.1f} MB": "Space freed: {mb:.1f} MB",
    "Permiso requerido": "Permission required",

    # --- v60-telemetry.py (V60 Monitor) ---
    "V60 Monitor": "V60 Monitor",
    "Monitor V60": "V60 Monitor",
    "Iniciando...": "Starting...",
    "Pausar": "Pause",
    "Seguir": "Resume",
    "ESTADO ACTUAL": "CURRENT STATUS",
    "RENDIMIENTO EN TIEMPO REAL": "REAL-TIME PERFORMANCE",
    "BATERÍA Y TEMPERATURA": "BATTERY & TEMPERATURE",
    "Temp °C": "Temp °C",
    "Vatios": "Watts",
    "Estado de energía": "Power status",
    "Voltaje y corriente": "Voltage & current",
    "ESTADÍSTICAS DE ESTA SESIÓN": "SESSION STATISTICS",
    "CPU Prom / Pico": "CPU Avg / Peak",
    "Calor / Potencia": "Heat / Power",
    "Disco Máx R / W": "Disk Max R / W",
    "Datos Sesión": "Session Data",
    "ACTIVIDAD PRINCIPAL AHORA": "TOP ACTIVITY NOW",
    "Disco y Red": "Disk & Network",
    "NÚCLEOS DEL PROCESADOR (KRYO 585)": "CPU CORES (KRYO 585)",
    "Perfil: --": "Governor: --",
    "Térmica: --": "Thermal: --",
    "Núcleo {i} · {tag}": "Core {i} · {tag}",
    "GRÁFICOS ADRENO 650": "ADRENO 650 GPU",
    "Frecuencia actual": "Current frequency",
    "Límites CPU (LTL/BIG/PRM)": "CPU limits (LTL/BIG/PRM)",
    "SENSORES DE TEMPERATURA": "TEMPERATURE SENSORS",
    "Procesador Prime": "Prime CPU",
    "Núcleos Grandes": "Big Cores",
    "Gráficos GPU": "GPU Graphics",
    "Chip de Carga": "Charger IC",
    "Batería": "Battery",
    "Antena Wi-Fi": "Wi-Fi Radio",
    "Memoria RAM": "RAM Memory",
    "TRÁFICO DE RED EN VIVO": "LIVE NETWORK TRAFFIC",
    "Bajada KB/s": "Down KB/s",
    "Subida KB/s": "Up KB/s",
    "Red Wi-Fi": "Wi-Fi Network",
    "Dirección IP": "IP Address",
    "Conexiones activas": "Active connections",
    "ALMACENAMIENTO UFS 3.0": "UFS 3.0 STORAGE",
    "Escritura MB/s": "Write MB/s",
    "Lectura MB/s": "Read MB/s",
    "Espacio interno": "Internal storage",
    "Velocidad / Caché": "Speed / Cache",
    "Tarjeta microSD": "microSD card",
    "MEMORIA RAM & ZRAM": "RAM & ZRAM MEMORY",
    "Memoria RAM usada": "Used RAM",
    "Memoria ZRAM / Swap": "ZRAM / Swap memory",
    "Swappiness / Caché": "Swappiness / Cache",
    "CARGA, BATERÍA Y USB-C": "CHARGING, BATTERY & USB-C",
    "Estado de carga": "Charge status",
    "Capacidad / Salud": "Capacity / Health",
    "Protocolo / Límite": "Protocol / Limit",
    "Rol USB-C": "USB-C role",
    "DisplayPort Alt Mode": "DisplayPort Alt Mode",
    "PANTALLA, AUDIO Y HARDWARE": "DISPLAY, AUDIO & HARDWARE",
    "Pantalla / Escala": "Display / Scale",
    "Brillo OLED": "OLED brightness",
    "Monitor externo": "External display",
    "Orientación": "Orientation",
    "Quad DAC / Jack 3.5": "Quad DAC / 3.5mm Jack",
    "Sensores / Cámaras / USB": "Sensors / Cameras / USB",
    "SERVICIOS Y ENTORNOS": "SERVICES & ENVIRONMENTS",
    "Waydroid (Android)": "Waydroid (Android)",
    "Completa": "Full",
    "APLICACIONES Y PROCESOS ACTIVOS": "ACTIVE APPS & PROCESSES",
    "Por CPU": "By CPU",
    "Por RAM": "By RAM",
    "Activas": "Active",
    "◉\nResumen": "◉\nSummary",
    "⚡\nMotor": "⚡\nEngine",
    "⇅\nRed/Disco": "⇅\nNet/Disk",
    "◈\nMóvil": "◈\nDevice",
    "☰\nApps": "☰\nApps",
    "Sin conexión": "Disconnected",
    "Sin IP": "No IP",
    "Buscando...": "Scanning...",
    "Activo {h}h{m:02d}m · {w}×{hpx} (x{dpr:.2g})": "Up {h}h{m:02d}m · {w}×{hpx} (x{dpr:.2g})",
    "Cargando": "Charging",
    "Descarga": "Discharging",
    "Bypass USB-C": "USB-C Bypass",
    "{cap}% · {estado} · {w_pwr:.1f}W{est}": "{cap}% · {estado} · {w_pwr:.1f}W{est}",
    "{estado} ({bt:.1f}°C)": "{estado} ({bt:.1f}°C)",
    "{v:.2f}V · {ma:+.0f}mA · Salud {hl}%": "{v:.2f}V · {ma:+.0f}mA · Health {hl}%",
    "Tiempo: {m}m {s:02d}s": "Time: {m}m {s:02d}s",
    "GPU máx {val:.0f}%": "GPU max {val:.0f}%",
    "Pico {val:.1f} W": "Peak {val:.1f} W",
    "MB/s lectura / esc.": "MB/s read / write",
    "↑{val:.1f}M subidos": "↑{val:.1f}M uploaded",
    "Caliente ({tc}°C)": "Hot ({tc}°C)",
    "Templado ({tc}°C)": "Warm ({tc}°C)",
    "Fresco ({tc}°C)": "Cool ({tc}°C)",
    "No insertada": "Not inserted",
    "Sin montar": "Unmounted",
    "{cap}% · {cn}/{cf} mAh (Salud {hl}%)": "{cap}% · {cn}/{cf} mAh (Health {hl}%)",
    "Conectado ({mode})": "Connected ({mode})",
    "Reposo": "Idle",
    "Detenido": "Stopped",
    "{cnt} procesos activos": "{cnt} active processes",
    "{w}×{h} (escala x{dpr:.2g})": "{w}×{h} (scale x{dpr:.2g})",
    "{cam} cám · {usb} USB": "{cam} cam · {usb} USB",
    "{v} ({mode})": "{v} ({mode})",
    "{st} ({mode})": "{st} ({mode})",

    # --- v60-float-hub.py & v60-float-hubd.py ---
    "V60 Hub Flotante": "V60 Floating Hub",
    "Burbuja flotante con acciones rápidas y mapeador de teclas en Wayland": "Floating bubble with quick actions and Wayland key mapper",
    "CONTROL PRINCIPAL": "MAIN CONTROL",
    "Activar Hub Flotante": "Enable Floating Hub",
    "Desactivar Hub Flotante": "Disable Floating Hub",
    "Abrir panel": "Open panel",
    "Botones ON/OFF": "Pads ON/OFF",
    "Abriendo panel flotante...": "Opening floating panel...",
    "Botones en pantalla: {st}": "On-screen pads: {st}",
    "Reiniciando v60-float-hub.service...": "Restarting v60-float-hub.service...",
    "PERFILES RÁPIDOS": "QUICK PRESETS",
    "Asistente Diario": "Daily Assistant",
    "Uso general y accesos rápidos": "Daily use and quick toggles",
    "Una Mano": "One-Handed",
    "Burbuja abajo-derecha accesible": "Reachable bottom-right bubble",
    "Gaming / DP": "Gaming / DP",
    "Botones activos y baja opacidad": "Active pads and low opacity",
    "Discreto": "Discreet",
    "Burbuja mini muy translúcida": "Mini highly translucent bubble",
    "ACCESOS EN VIVO DEL MÓVIL": "LIVE DEVICE TOGGLES",
    "Ratón ON": "Mouse ON",
    "Ratón OFF": "Mouse OFF",
    "Compacto": "Compact",
    "Móvil": "Mobile",
    "APARIENCIA DE LA BURBUJA": "BUBBLE APPEARANCE",
    "Tamaño de burbuja": "Bubble size",
    "Opacidad en reposo": "Idle opacity",
    "Acoplamiento al borde": "Edge snap",
    "Izquierda": "Left",
    "Derecha": "Right",
    "Libre": "Free",
    "Burbuja {sz}px · Opacidad {op}% · {n} botones · {sn}": "Bubble {sz}px · Opacity {op}% · {n} pads · {sn}",
    "OPCIONES DEL PANEL FLOTANTE": "FLOATING PANEL OPTIONS",
    "Mostrar monitor en panel": "Show monitor in panel",
    "Mostrar brillo y volumen": "Show brightness and volume",
    "Vibración háptica al tocar": "Haptic feedback on tap",
    "ACCESOS VISIBLES EN EL PANEL": "VISIBLE PANEL SHORTCUTS",
    "Elige qué botones rápidos aparecen al abrir la burbuja.": "Choose which quick shortcuts appear in the hub panel.",
    "BOTONES FLOTANTES (TECLAS / TOQUES)": "FLOATING PADS (KEYS / TAPS)",
    "Mostrar botones en pantalla": "Show pads on screen",
    "Modo edición (arrastrar en pantalla)": "Edit mode (drag on screen)",
    "+ Añadir botón": "+ Add pad",
    "+ Botón": "+ Pad",
    "Limpiar todos": "Clear all",
    "Sin botones flotantes. Pulsa '+ Añadir botón' para crear teclas o toques.": "No floating pads yet. Tap '+ Add pad' to create keys or taps.",
    "Editar": "Edit",
    "Tecla: {k}": "Key: {k}",
    "Acción: {a}": "Action: {a}",
    "Toque remoto: ({x}%, {y}%)": "Remote tap: ({x}%, {y}%)",
    "Nuevo botón flotante": "New floating pad",
    "Editar botón flotante": "Edit floating pad",
    "Etiqueta en pantalla (máx. 8 car.)": "On-screen label (max 8 chars)",
    "Tipo de botón": "Pad type",
    "Tecla / Atajo (sin robar foco)": "Key / Shortcut (no focus steal)",
    "Acción rápida del sistema": "Quick system action",
    "Toque remoto en pantalla (X%, Y%)": "Remote screen tap (X%, Y%)",
    "Tecla o combinación": "Key or combination",
    "Acción del sistema": "System action",
    "Destino X: {pct}%": "Target X: {pct}%",
    "Destino Y: {pct}%": "Target Y: {pct}%",
    "Tamaño: {px} px": "Size: {px} px",
    "Cancelar": "Cancel",
    "Guardar": "Save",
    "Iniciar Hub al abrir sesión": "Start Hub on session login",
    "Mudo": "Muted",
    "◉\nControl": "◉\nControl",
    "⚙\nBurbuja": "⚙\nBubble",
    "✦\nBotones": "✦\nPads",
    "Teclado": "Keyboard",
    "Escala": "Scale",
    "Auto-rotar": "Auto-rotate",
    "Captura": "Screenshot",
    "No molestar": "Do Not Disturb",
    "Notif.": "Notif.",
    "Monitor": "Monitor",
    "Nav Config": "Nav Config",
    "Ratón Config": "Mouse Config",
    "Escape (Esc)": "Escape (Esc)",
    "Espacio": "Space",
    "Enter": "Enter",
    "Tab": "Tab",
    "Alt + Tab": "Alt + Tab",
    "Alt + F4 (Cerrar)": "Alt + F4 (Close)",
    "Ctrl + C (Copiar)": "Ctrl + C (Copy)",
    "Ctrl + V (Pegar)": "Ctrl + V (Paste)",
    "Ctrl + Z (Deshacer)": "Ctrl + Z (Undo)",
    "F11 (Pant. completa)": "F11 (Fullscreen)",
    "Flecha Arriba": "Arrow Up",
    "Flecha Abajo": "Arrow Down",
    "Flecha Izquierda": "Arrow Left",
    "Flecha Derecha": "Arrow Right",
    "Tecla W": "W Key",
    "Tecla A": "A Key",
    "Tecla S": "S Key",
    "Tecla D": "D Key",

    # --- v60-float-hub Gamepad & Multi-Section Hub ---
    "V60 Mando y Hub": "V60 Gamepad & Hub",
    "MANDO VIRTUAL EN PANTALLA": "ON-SCREEN VIRTUAL GAMEPAD",
    "Activar Mando Flotante": "Enable Floating Gamepad",
    "Desactivar Mando Flotante": "Disable Floating Gamepad",
    "Mando Xbox 360 virtual + Teclado/Ratón multitáctil sobre Wayland": "Virtual Xbox 360 gamepad + multi-touch Keyboard/Mouse on Wayland",
    "Abrir Hub": "Open Hub",
    "HUD": "HUD",
    "Editar en pantalla": "Edit on screen",
    "Controles": "Controls",
    "PERFIL DE MANDO": "GAMEPAD PROFILE",
    "PERFILES DE MANDO": "GAMEPAD PROFILES",
    "+ Nuevo perfil": "+ New profile",
    "Restaurar perfil": "Reset profile",
    "Nuevo perfil": "New profile",
    "Nombre del perfil:": "Profile name:",
    "Perfil restaurado": "Profile restored",
    "Perfil: {name} · {n} controles": "Profile: {name} · {n} controls",
    "MODO DE ENTRADA Y SENSIBILIDAD": "INPUT MODE & SENSITIVITY",
    "Modo del dispositivo virtual": "Virtual device mode",
    "Xbox 360": "Xbox 360",
    "Híbrido": "Hybrid",
    "Zona muerta sticks": "Stick deadzone",
    "Zona muerta sticks: {pct}%": "Stick deadzone: {pct}%",
    "Sensibilidad cámara": "Camera sensitivity",
    "Sensibilidad cámara: {val}": "Camera sensitivity: {val}",
    "Vibración háptica al pulsar": "Haptic feedback on press",
    "Modo edición activado sobre la pantalla": "On-screen edit mode enabled",
    "VISTA PREVIA EN VIVO (ARRASTRA CONTROLES)": "LIVE PREVIEW (DRAG CONTROLS)",
    "+ Stick": "+ Stick",
    "+ Cruceta": "+ D-Pad",
    "CONTROLES DEL PERFIL": "PROFILE CONTROLS",
    "No hay controles en este perfil.": "No controls in this profile.",
    "Nuevo control en pantalla": "New on-screen control",
    "Editar control": "Edit control",
    "Etiqueta corta (máx. 6 car.)": "Short label (max 6 chars)",
    "Tipo de control": "Control type",
    "Botón (Xbox / Tecla / Clic)": "Button (Xbox / Key / Click)",
    "Stick Izquierdo / WASD": "Left Stick / WASD",
    "Stick Derecho / Cámara": "Right Stick / Camera",
    "Cruceta (D-Pad / Flechas)": "D-Pad / Arrow Keys",
    "Acción asignada": "Assigned action",
    "Color del control": "Control color",
    "Azul": "Blue",
    "Verde": "Green",
    "Rojo": "Red",
    "Naranja": "Orange",
    "Morado": "Purple",
    "Cian": "Cyan",
    "Gris": "Gray",
    "Opacidad: {pct}%": "Opacity: {pct}%",
    "SECCIÓN TECLADO Y ATAJOS PC": "PC KEYBOARD & SHORTCUTS SECTION",
    "El Hub flotante incluye una pestaña dedicada de teclado PC (Esc, Tab, F1-F12, Alt+Tab, Alt+Enter, Ctrl, flechas) y teclado Plasma.": "The floating Hub includes a dedicated PC keyboard tab (Esc, Tab, F1-F12, Alt+Tab, Alt+Enter, Ctrl, arrows) and Plasma keyboard.",
    "Alternar Teclado Virtual Plasma": "Toggle Plasma Virtual Keyboard",
    "TECLAS PC Y ATAJOS EN JUEGO": "PC KEYS & IN-GAME SHORTCUTS",
    "Teclado Plasma": "Plasma Keyboard",
    "RENDIMIENTO CPU / GPU": "CPU / GPU PERFORMANCE",
    "RENDIMIENTO CPU / GPU Y UTILIDADES": "CPU / GPU PERFORMANCE & TOOLS",
    "Perfil de rendimiento del móvil": "Device performance profile",
    "Ahorro": "Powersave",
    "Máximo": "Max Perf",
    "BOTÓN ATRÁS EN JUEGOS": "IN-GAME BACK BUTTON",
    "Botón Atrás por defecto en juegos": "Default Back button in games",
    "Bloq.": "Block",
    "SALIDA DISPLAYPORT / MONITOR": "DISPLAYPORT / MONITOR OUTPUT",
    "HERRAMIENTAS V60": "V60 TOOLS",
    "Nav": "Nav",
    "Ratón": "Mouse",
    "Mostrar mini HUD (Bat/W/Temp/RAM)": "Show mini HUD (Bat/W/Temp/RAM)",
    "Restablecer todo": "Reset all",
    "Tam -": "Size -",
    "Tam +": "Size +",
    "Opac -": "Opac -",
    "Opac +": "Opac +",
    "✓ Listo": "✓ Done",
    "🎮 Mando": "🎮 Pad",
    "⌨ Teclado": "⌨ Keys",
    "🛠 Utilidades": "🛠 Tools",
    "🎮\nMando": "🎮\nGamepad",
    "✦\nEditor": "✦\nEditor",
    "⌨\nUtilidades": "⌨\nTools",
    "Xbox Completo": "Full Xbox",
    "Shooter / FPS": "Shooter / FPS",
    "Retro / Arcade": "Retro / Arcade",
    "Teclado Rápido": "Quick Keys",
    "Stick Izquierdo Xbox": "Xbox Left Stick",
    "Stick Derecho Xbox": "Xbox Right Stick",
    "Teclado W / A / S / D": "Keyboard W / A / S / D",
    "Teclado Flechas": "Keyboard Arrows",
    "Ratón Cámara (FPS)": "Camera Mouse (FPS)",
    "Cruceta Xbox (D-Pad)": "Xbox D-Pad",
    "Xbox: Botón A": "Xbox: A Button",
    "Xbox: Botón B": "Xbox: B Button",
    "Xbox: Botón X": "Xbox: X Button",
    "Xbox: Botón Y": "Xbox: Y Button",
    "Xbox: Gatillo LB": "Xbox: LB Bumper",
    "Xbox: Gatillo RB": "Xbox: RB Bumper",
    "Xbox: Gatillo LT (Analógico)": "Xbox: LT Trigger (Analog)",
    "Xbox: Gatillo RT (Analógico)": "Xbox: RT Trigger (Analog)",
    "Xbox: Start / Menú": "Xbox: Start / Menu",
    "Xbox: Select / Back": "Xbox: Select / Back",
    "Xbox: Click Stick Izq (L3)": "Xbox: Left Stick Click (L3)",
    "Xbox: Click Stick Der (R3)": "Xbox: Right Stick Click (R3)",
    "Xbox: Botón Guía": "Xbox: Guide Button",
    "Ratón: Clic Izquierdo": "Mouse: Left Click",
    "Ratón: Clic Derecho": "Mouse: Right Click",
    "Tecla: Espacio (Saltar)": "Key: Space (Jump)",
    "Tecla: Shift (Correr)": "Key: Shift (Sprint)",
    "Tecla: Ctrl (Agacharse)": "Key: Ctrl (Crouch)",
    "Tecla: E (Interactuar)": "Key: E (Interact)",
    "Tecla: R (Recargar)": "Key: R (Reload)",
    "Tecla: F (Usar)": "Key: F (Use)",
    "Tecla: Q": "Key: Q",
    "Tecla: C": "Key: C",
    "Tecla: Escape": "Key: Escape",
    "Tecla: Enter": "Key: Enter",
    "Tecla: Tab": "Key: Tab",
    "Tecla: 1": "Key: 1",
    "Tecla: 2": "Key: 2",
    "Tecla: 3": "Key: 3",
    "Tecla: 4": "Key: 4",
    "Atajo: Alt + Tab": "Shortcut: Alt + Tab",
    "Atajo: Alt + Enter": "Shortcut: Alt + Enter",
    "Atajo: Alt + F4": "Shortcut: Alt + F4",
    "ESTILO DE BOTONES": "BUTTON STYLE",
    "Estilo visual de los botones": "Visual button style",
    "Opacidad global del mando": "Global gamepad opacity",
    "Opacidad global del mando: {pct}%": "Global gamepad opacity: {pct}%",
    "Blanco Transparente": "Transparent White",
    "Solo Borde Fino": "Thin Outline Only",
    "Cristal Ahumado": "Smoked Glass",
    "Colores Xbox": "Xbox Colors",
    "Neón Cian": "Cyan Neon",
    "MONITOR EN VIVO": "LIVE MONITOR",
    "MONITOR EN VIVO Y MINI HUD": "LIVE MONITOR & MINI HUD",
    "MINI HUD EN PANTALLA": "ON-SCREEN MINI HUD",
    "Mostrar mini HUD en pantalla": "Show on-screen mini HUD",
    "Detalle del mini HUD": "Mini HUD detail",
    "Compacto (Bat · W · °C)": "Compact (Bat · W · °C)",
    "Completo (CPU · GPU · °C · Bat)": "Full (CPU · GPU · °C · Bat)",
    "Completo": "Full",
    "📊 Monitor": "📊 Monitor",
    "📊\nMonitor": "📊\nMonitor",
    "⊞ Cuadrícula: ON": "⊞ Grid: ON",
    "⊞ Cuadrícula: OFF": "⊞ Grid: OFF",
    "⌖ Centrar X": "⌖ Center X",
    "⌖ Centrar Y": "⌖ Center Y",
    "⌖ Centro 50%": "⌖ Center 50%",
    "{name} centrado ({axis})": "{name} centered ({axis})",
    "⊞ Cuadrícula": "⊞ Grid",
    "⊞ Libre": "⊞ Free",
    "⌖ Centro X": "⌖ Center X",
    "⌖ Centro Y": "⌖ Center Y",
    "⏻ Cerrar Hub": "⏻ Close Hub",
    "⚙ Ajustes": "⚙ Settings",
    "Ocultar": "Hide",
    "Mando": "Gamepad",
    "Tecla": "Key",
    "Tecla: F1": "Key: F1",
    "Tecla: F5": "Key: F5",
    "+ Botón Mando": "+ Pad Button",
    "+ Tecla": "+ Key",
    "+ Añadir tecla en pantalla": "+ Add on-screen key",
    "Toca un botón o añade uno nuevo": "Tap a button or add a new one",
    "+ Mando": "+ Pad",
    "⇄ Acción": "⇄ Action",
    "✕ Quitar": "✕ Remove",
    "⊞ Cuad.": "⊞ Grid",
    "+ Tecla / Ratón": "+ Key / Mouse",
    "+ Stick / WASD": "+ Stick / WASD",
    "+ Cruceta / Flechas": "+ D-Pad / Arrows",
    "No hay controles en esta vista.": "No controls in this view.",
    "Quitar": "Remove",
    "Sin asignar": "Unassigned",
    "Ratón: Clic Central": "Mouse: Middle Click",
    "Tecla: Retroceso": "Key: Backspace",
    "Tecla: Suprimir": "Key: Delete",
    "Tecla: Alt": "Key: Alt",
    "Atajo: {combo}": "Shortcut: {combo}",
    "Asignar tecla o acción": "Assign key or action",
    "Asignado: {name}": "Assigned: {name}",
    "Buscar tecla o acción (ej. Espacio, W, A, F5, Clic)...": "Search key or action (e.g. Space, W, A, F5, Click)...",
    "Buscar tecla o acción...": "Search key or action...",
    "Etiqueta:": "Label:",
    "Todas": "All",
    "+ Tecla en blanco": "+ Blank button",
    "🔍 Buscar / Asignar": "🔍 Search / Assign",
    "+ Stick / Cruceta": "+ Stick / D-Pad",
    "Asignar": "Assign",
    "Tecla en blanco añadida; muévela y pulsa Buscar / Asignar": "Blank button added; drag it and tap Search / Assign",
    "+ Blanco": "+ Blank",
    "🔍 Asignar": "🔍 Assign",

    # --- v60-app-manager.py (Compactador de ventanas) ---
    "Compactador de ventanas": "Window compactor",
    "COMPACTADOR DE VENTANAS": "WINDOW COMPACTOR",
    "Compactador global": "Global compactor",
    "Adapta automáticamente las ventanas al ajuste de pantalla del sistema.": "Automatically fits windows to the system display scale.",
    "Aplica la escala compacta del sistema (1.5x) en tiempo real al usar apps activadas y vuelve a 2.65x al salir.": "Applies system compact scale (1.5x) in real time for enabled apps and returns to 2.65x on exit.",
    "Adapta el tamaño y encuadre de cada ventana al área útil de la pantalla sin cambiar la escala global.": "Fits each app window size and bounds to the usable screen area without changing global scale.",
    "Reiniciar aplicación": "Restart application",
    "{name} ya está abierta. ¿Reiniciarla ahora para aplicar el ajuste de ventana?": "{name} is currently open. Restart it now to apply the window scaling?",
    "POR APLICACIÓN (ENCENDIDO / APAGADO)": "PER APPLICATION (ON / OFF)",
    "Buscar aplicación...": "Search application...",
    "Ventanas": "Windows",

    # --- Traducciones faltantes (v60-nav-config, v60-telemetry, v60-app-manager, v60-float-hub) ---
    "Activada (fija)": "Enabled (fixed)",
    "Barra fija estilo Android (no gira en horizontal)": "Android-style fixed bar (stays on edge in landscape)",
    "Error": "Error",
    "No se encontró ejecutable para esta app.": "No executable found for this app.",
    "No se encontró paquete APT para desinstalar.": "No APT package found to uninstall.",
    "No se pudo asociar un paquete APT a esta app.": "Could not match an APT package for this app.",
    # --- v60-display-ctl.py ---
    "V60 DisplayPort / HDMI": "V60 DisplayPort / HDMI",
    "USB-C Alt Mode • DP 1.4 HBR3 (hasta 4K@60Hz)": "USB-C Alt Mode • DP 1.4 HBR3 (up to 4K@60Hz)",
    "● Desconectado": "● Disconnected",
    "● Conectado": "● Connected",
    "Conecta un monitor o TV por USB-C DisplayPort / HDMI.": "Connect a monitor or TV via USB-C DisplayPort / HDMI.",
    "Audio TV (HDMI)": "TV Audio (HDMI)",
    "Móvil Horizontal": "Phone Landscape",
    "Apagar OLED (PC)": "OLED Off (PC)",
    "Modo Touchpad (Ratón)": "Touchpad Mode (Mouse)",
    "MODO DE PANTALLA": "DISPLAY MODE",
    "Escritorio PC": "PC Desktop",
    "Espejo": "Mirror",
    "Extendido": "Extended",
    "Solo Móvil": "Phone Only",
    "ESCALA DEL MONITOR EXTERNO": "EXTERNAL MONITOR SCALE",
    "ROTACIÓN DEL MONITOR EXTERNO": "EXTERNAL MONITOR ROTATION",
    "PRESETS RÁPIDOS LG V60 (DP 1.4 HBR3)": "LG V60 QUICK PRESETS (DP 1.4 HBR3)",
    "TODAS LAS RESOLUCIONES EDID DEL MONITOR": "ALL MONITOR EDID RESOLUTIONS",
    "Instala el módulo 'mouse' (install-v60-apps.sh mouse) para usar el Touchpad táctil.": "Install the 'mouse' module (install-v60-apps.sh mouse) to use Touchpad mode.",
    "Sin monitor externo • USB-C DP 1.4 HBR3 listo": "No external monitor • USB-C DP 1.4 HBR3 ready",
    "Conecta un cable o hub USB-C a HDMI/DisplayPort para activar 4K@60Hz, Escritorio PC y audio HDMI.": "Connect a USB-C to HDMI/DisplayPort cable or hub to enable 4K@60Hz, PC Desktop and HDMI audio.",
    "Modo automático": "Auto mode",
    "{ext} • {cur} • DP 1.4 Alt Mode": "{ext} • {cur} • DP 1.4 Alt Mode",
    "Monitor activo: {ext} ({cur}) · {n} modos EDID detectados.": "Active monitor: {ext} ({cur}) · {n} EDID modes detected.",
    " • Activo": " • Active",
    " • Preferido": " • Preferred",
}


def tr(text: str, **kwargs) -> str:
    """Translate Spanish source string to active system language and format kwargs."""
    out = text if get_lang() == "es" else EN_MAP.get(text, text)
    if kwargs:
        try:
            return out.format(**kwargs)
        except Exception:
            return out
    return out


def _app_sock_path(app_id: str) -> str:
    return f"/run/user/{os.getuid()}/v60-app-{app_id}.sock"


def try_raise_existing(app_id: str) -> bool:
    """If an instance for app_id is already running, ask it to raise and return True."""
    import socket

    sock_path = _app_sock_path(app_id)
    if not os.path.exists(sock_path):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(0.45)
            s.connect(sock_path)
            s.sendall(b"raise\n")
            return s.recv(64).decode("utf-8", errors="ignore").strip() == "ok"
    except OSError:
        return False


def bind_single_instance(app, app_id: str, window) -> None:
    """Register Wayland desktopFileName and single-instance raise listener on window."""
    import socket
    import threading
    from PyQt6.QtCore import QObject, Qt, pyqtSignal

    try:
        app.setDesktopFileName(app_id)
    except Exception:
        pass

    sock_path = _app_sock_path(app_id)
    try:
        os.makedirs(os.path.dirname(sock_path), exist_ok=True)
        if os.path.exists(sock_path):
            os.unlink(sock_path)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(sock_path)
        os.chmod(sock_path, 0o600)
        srv.listen(4)
    except OSError:
        return

    class _RaiseBridge(QObject):
        raised = pyqtSignal()

    bridge = _RaiseBridge(app)

    def _bring_front():
        try:
            window.setWindowState((window.windowState() & ~Qt.WindowState.WindowMinimized) | Qt.WindowState.WindowActive)
            window.show()
            window.raise_()
            window.activateWindow()
        except Exception:
            pass

    bridge.raised.connect(_bring_front)

    def _serve():
        while True:
            try:
                conn, _ = srv.accept()
            except OSError:
                break
            with conn:
                cmd = conn.recv(64).decode("utf-8", errors="ignore").strip().lower()
                if cmd == "raise":
                    bridge.raised.emit()
                    conn.sendall(b"ok\n")
                else:
                    conn.sendall(b"err\n")

    def _cleanup():
        try:
            srv.close()
        except OSError:
            pass
        try:
            if os.path.exists(sock_path):
                os.unlink(sock_path)
        except OSError:
            pass

    app.aboutToQuit.connect(_cleanup)
    threading.Thread(target=_serve, daemon=True).start()
