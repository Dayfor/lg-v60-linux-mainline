#!/usr/bin/env python3
"""Daemon HTTP para el botón Atrás contextual, háptico y layout en vivo de la barra en LG V60."""

import hmac
import http.server
import json
import os
import secrets
import socket
import subprocess
import threading
import urllib.parse

CONFIG_PATH = os.path.expanduser("~/.config/v60-nav-back.json")
YDOTOOL_SOCK = "/run/ydotool.socket"
MOUSE_SOCK = "/run/v60-mouse.sock"
TOKEN_PATH = os.path.join(
    os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}",
    "v60-nav-back.token",
)
AUTH_TOKEN = ""
PANEL_EVENT = threading.Event()


def init_auth_token() -> str:
    global AUTH_TOKEN
    try:
        if os.path.isfile(TOKEN_PATH):
            st = os.stat(TOKEN_PATH)
            if st.st_uid == os.getuid():
                with open(TOKEN_PATH, "r", encoding="utf-8") as f:
                    existing = f.read().strip()
                if len(existing) >= 32:
                    os.chmod(TOKEN_PATH, 0o600)
                    AUTH_TOKEN = existing
                    return AUTH_TOKEN
    except OSError:
        pass
    AUTH_TOKEN = secrets.token_hex(24)
    try:
        os.makedirs(os.path.dirname(TOKEN_PATH), exist_ok=True)
        fd = os.open(TOKEN_PATH, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(AUTH_TOKEN + "\n")
        os.chmod(TOKEN_PATH, 0o600)
    except OSError:
        pass
    return AUTH_TOKEN


def send_mouse_key(k: int, m: int) -> bool:
    if not os.path.exists(MOUSE_SOCK):
        return False
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(0.4)
            s.connect(MOUSE_SOCK)
            s.sendall(f"key {k} {m}\n".encode("ascii"))
            return s.recv(32).decode("ascii", errors="ignore").strip() == "ok"
    except OSError:
        return False

DEFAULT_PANEL = {
    "order": ["tasks", "home", "back", "close"],
    "visible": {
        "tasks": True,
        "home": True,
        "back": True,
        "close": True,
        "rotate": True,
        "keyboard": True,
    },
    "android_fixed_bar": False,
}

DEFAULT_CFG = {
    "global": "universal",
    "haptic": True,
    "haptic_ms": 18,
    "apps": {
        "steam": "esc",
        "waydroid": "back",
        "chromium": "alt+left",
        "firefox": "alt+left",
        "dolphin": "alt+left",
    },
    "panel": DEFAULT_PANEL,
}

PRESETS = {
    "universal": ["158:1", "158:0"],
    "esc":       ["1:1", "1:0"],
    "alt+left":  ["56:1", "105:1", "105:0", "56:0"],
    "back":      ["158:1", "158:0"],
    "backspace": ["14:1", "14:0"],
    "alt+f4":    ["56:1", "62:1", "62:0", "56:0"],
    "alt+tab":   ["56:1", "15:1", "15:0", "56:0"],
    "ctrl+z":    ["29:1", "44:1", "44:0", "29:0"],
    "none":      [],
}
ALT_LEFT_HINT = ("chromium", "brave", "firefox", "dolphin", "nautilus", "vivaldi", "epiphany", "falkon", "angelfish")


def normalize_panel(panel):
    if not isinstance(panel, dict):
        panel = {}
    raw_order = panel.get("order") or DEFAULT_PANEL["order"]
    valid_ids = ["tasks", "home", "back", "close"]
    order = [x for x in raw_order if x in valid_ids]
    for x in valid_ids:
        if x not in order:
            order.append(x)
    raw_vis = panel.get("visible") or {}
    vis = {}
    for k, dv in DEFAULT_PANEL["visible"].items():
        vis[k] = bool(raw_vis.get(k, dv))
    return {
        "order": order,
        "visible": vis,
        "android_fixed_bar": bool(panel.get("android_fixed_bar", False)),
    }


def load_config():
    if not os.path.exists(CONFIG_PATH):
        try:
            os.makedirs(os.path.dirname(CONFIG_PATH), exist_ok=True)
            with open(CONFIG_PATH, "w", encoding="utf-8") as f:
                json.dump(DEFAULT_CFG, f, indent=2)
        except OSError:
            pass
        return json.loads(json.dumps(DEFAULT_CFG))
    try:
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            cfg = json.load(f)
        if not isinstance(cfg, dict):
            return json.loads(json.dumps(DEFAULT_CFG))
        cfg.setdefault("global", "universal")
        cfg.setdefault("haptic", True)
        cfg.setdefault("haptic_ms", 18)
        cfg.setdefault("apps", {})
        cfg["panel"] = normalize_panel(cfg.get("panel"))
        return cfg
    except Exception:
        return json.loads(json.dumps(DEFAULT_CFG))


def trigger_haptic(ms=18):
    ms = max(5, min(80, int(ms)))
    try:
        from gi.repository import Gio, GLib
        sys_bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        sys_bus.call_sync(
            "com.lomiri.hfd",
            "/com/lomiri/hfd",
            "com.lomiri.hfd.Vibrator",
            "vibrate",
            GLib.Variant("(i)", (ms,)),
            None,
            Gio.DBusCallFlags.NONE,
            150,
            None,
        )
        return True
    except Exception:
        pass
    try:
        subprocess.run(
            ["busctl", "call", "com.lomiri.hfd", "/com/lomiri/hfd", "com.lomiri.hfd.Vibrator", "vibrate", "i", str(ms)],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
        )
        return True
    except Exception:
        return False


def hfd_available():
    try:
        from gi.repository import Gio, GLib
        sys_bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        res = sys_bus.call_sync(
            "org.freedesktop.DBus",
            "/org/freedesktop/DBus",
            "org.freedesktop.DBus",
            "NameHasOwner",
            GLib.Variant("(s)", ("com.lomiri.hfd",)),
            None,
            Gio.DBusCallFlags.NONE,
            150,
            None,
        )
        return bool(res.unpack()[0])
    except Exception:
        return False


def get_wayland_active_class():
    try:
        from gi.repository import Gio, GLib
        rt_dir = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
        js_path = os.path.join(rt_dir, "v60_backd_win.js")
        fd = os.open(js_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write('var w=workspace.activeWindow;callDBus("org.v60.BackD","/","org.v60.BackD","Win",w?String(w.resourceClass||""):"");\n')
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        loop = GLib.MainLoop()
        res = [""]
        ni = Gio.DBusNodeInfo.new_for_xml(
            '<node><interface name="org.v60.BackD"><method name="Win"><arg type="s" name="c" direction="in"/></method></interface></node>'
        )

        def on_call(_conn, _sender, _path, _iface, method, params, inv):
            if method == "Win":
                res[0] = params.unpack()[0]
            inv.return_value(None)
            if loop.is_running():
                loop.quit()

        rid = bus.register_object("/", ni.interfaces[0], on_call, None, None)
        oid = Gio.bus_own_name_on_connection(bus, "org.v60.BackD", Gio.BusNameOwnerFlags.REPLACE, None, None)
        try:
            px = Gio.DBusProxy.new_sync(bus, Gio.DBusProxyFlags.NONE, None, "org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", None)
            try:
                px.call_sync("unloadScript", GLib.Variant("(s)", ("v60_backd_win",)), Gio.DBusCallFlags.NONE, 60, None)
            except Exception:
                pass
            sid_var = px.call_sync("loadScript", GLib.Variant("(ss)", (js_path, "v60_backd_win")), Gio.DBusCallFlags.NONE, 60, None)
            sid = sid_var.unpack()[0] if sid_var else -1
            if sid >= 0:
                spx = Gio.DBusProxy.new_sync(bus, Gio.DBusProxyFlags.NONE, None, "org.kde.KWin", f"/Scripting/Script{sid}", "org.kde.kwin.Script", None)
                spx.call_sync("run", None, Gio.DBusCallFlags.NONE, 60, None)
            else:
                px.call_sync("start", None, Gio.DBusCallFlags.NONE, 60, None)
            GLib.timeout_add(90, lambda: (loop.quit(), False)[1])
            loop.run()
            try:
                px.call_sync("unloadScript", GLib.Variant("(s)", ("v60_backd_win",)), Gio.DBusCallFlags.NONE, 60, None)
            except Exception:
                pass
        finally:
            Gio.bus_unown_name(oid)
            bus.unregister_object(rid)
        return res[0].lower().strip()
    except Exception:
        return ""


def get_active_context():
    info = []
    wl = get_wayland_active_class()
    if wl:
        info.append(wl)
    for disp in (":0", ":1"):
        try:
            env = os.environ.copy()
            env["DISPLAY"] = disp
            out = subprocess.check_output(["xprop", "-root", "_NET_ACTIVE_WINDOW"], env=env, stderr=subprocess.DEVNULL, text=True, timeout=0.2)
            wid = out.strip().split()[-1]
            if wid and wid != "0x0":
                wout = subprocess.check_output(["xprop", "-id", wid, "WM_CLASS", "WM_NAME"], env=env, stderr=subprocess.DEVNULL, text=True, timeout=0.2)
                info.append(wout.lower())
        except Exception:
            pass
    return "\n".join(info), wl


def resolve_action(cfg, win_part, wl):
    action = cfg.get("global", "universal")
    matched_rule = "global"
    apps = cfg.get("apps", {})
    for pattern, mapped in sorted(apps.items(), key=lambda kv: len(kv[0]), reverse=True):
        pat = pattern.lower().strip()
        if not pat:
            continue
        if pat in win_part:
            return mapped, pattern
    if "steam" in apps and ("gamescope" in wl or "steam" in wl):
        return apps["steam"], "steam"
    return action, matched_rule


class Handler(http.server.BaseHTTPRequestHandler):
    def _is_local_non_browser(self, parsed):
        host = (self.headers.get("Host") or "").strip().lower()
        if host and host not in ("127.0.0.1:18923", "localhost:18923"):
            return False
        for h in ("Origin", "Referer", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest"):
            if self.headers.get(h) is not None:
                return False
        if AUTH_TOKEN:
            hdr_tok = (self.headers.get("X-V60-Token") or "").strip()
            qs_tok = (urllib.parse.parse_qs(parsed.query).get("token", [""])[0] or "").strip()
            supplied = hdr_tok or qs_tok
            if not supplied or not hmac.compare_digest(supplied, AUTH_TOKEN):
                return False
        return True

    def _send_json(self, code, obj):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(obj).encode("utf-8"))

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        if not self._is_local_non_browser(parsed):
            self.send_response(403)
            self.end_headers()
            return
        if parsed.path == "/status":
            cfg = load_config()
            win_part, wl = get_active_context()
            action, rule = resolve_action(cfg, win_part, wl)
            self._send_json(200, {
                "ok": True,
                "active_wayland": wl,
                "ydotool": os.path.exists(YDOTOOL_SOCK),
                "hfd": hfd_available(),
                "resolved_action": action,
                "matched_rule": rule,
            })
            return

        if parsed.path == "/panel-layout":
            cfg = load_config()
            self._send_json(200, cfg["panel"])
            return

        if parsed.path == "/panel-reload":
            PANEL_EVENT.set()
            PANEL_EVENT.clear()
            cfg = load_config()
            self._send_json(200, {"ok": True, "panel": cfg["panel"]})
            return

        if parsed.path == "/panel-watch":
            changed = PANEL_EVENT.wait(timeout=25.0)
            cfg = load_config()
            self._send_json(200, {"changed": changed, "panel": cfg["panel"]})
            return

        if parsed.path == "/key":
            qs = urllib.parse.parse_qs(parsed.query)
            try:
                k = int(qs.get("k", ["0"])[0])
                m = int(qs.get("m", ["0"])[0])
            except (ValueError, TypeError):
                self._send_json(400, {"ok": False})
                return
            ok = send_mouse_key(k, m)
            self.send_response(200 if ok else 404)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return

        if parsed.path == "/vibrate":
            cfg = load_config()
            qs = urllib.parse.parse_qs(parsed.query)
            try:
                ms = max(1, min(200, int(qs.get("ms", [cfg.get("haptic_ms", 18)])[0])))
            except (ValueError, TypeError):
                self._send_json(400, {"ok": False, "error": "invalid ms"})
                return
            ok = trigger_haptic(ms)
            self._send_json(200, {"ok": ok, "ms": ms})
            return

        if parsed.path == "/back":
            cfg = load_config()
            win_part, wl = get_active_context()
            action, _rule = resolve_action(cfg, win_part, wl)

            if cfg.get("haptic", True) and action != "none":
                trigger_haptic(cfg.get("haptic_ms", 18))

            if action == "universal":
                keys = PRESETS["alt+left"] if any(h in win_part for h in ALT_LEFT_HINT) else PRESETS["back"]
            else:
                keys = PRESETS.get(action, PRESETS["back"])
            if keys and os.path.exists(YDOTOOL_SOCK):
                env = os.environ.copy()
                env["YDOTOOL_SOCKET"] = YDOTOOL_SOCK
                def _run_ydotool(cmd_keys, cmd_env):
                    try:
                        subprocess.run(["ydotool", "key"] + cmd_keys, env=cmd_env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
                    except Exception:
                        pass
                threading.Thread(target=_run_ydotool, args=(list(keys), env), daemon=True).start()

        self.send_response(200)
        self.end_headers()

    def log_message(self, *args):
        pass


class ReusableThreadingHTTPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True


if __name__ == "__main__":
    init_auth_token()
    load_config()
    ReusableThreadingHTTPServer(("127.0.0.1", 18923), Handler).serve_forever()
