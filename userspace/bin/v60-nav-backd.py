#!/usr/bin/env python3
import http.server, subprocess, os, json

CONFIG_PATH = os.path.expanduser("~/.config/v60-nav-back.json")

PRESETS = {
    "universal": ["56:1", "105:1", "105:0", "56:0", "158:1", "158:0"],
    "esc":       ["1:1", "1:0"],
    "alt+left":  ["56:1", "105:1", "105:0", "56:0"],
    "back":      ["158:1", "158:0"],
    "backspace": ["14:1", "14:0"],
}

def load_config():
    try:
        with open(CONFIG_PATH, "r") as f:
            return json.load(f)
    except Exception:
        return {"global": "universal", "apps": {"steam": "esc"}}

def get_active_context():
    info = []
    # 1. Consultar ventana activa en Xwayland (Steam, juegos, apps X11)
    for disp in (":0", ":1"):
        try:
            env = os.environ.copy()
            env["DISPLAY"] = disp
            out = subprocess.check_output(
                ["xprop", "-root", "_NET_ACTIVE_WINDOW"],
                env=env, stderr=subprocess.DEVNULL, text=True, timeout=0.3
            )
            wid = out.strip().split()[-1]
            if wid and wid != "0x0":
                wout = subprocess.check_output(
                    ["xprop", "-id", wid, "WM_CLASS", "WM_NAME"],
                    env=env, stderr=subprocess.DEVNULL, text=True, timeout=0.3
                )
                info.append(wout.lower())
        except Exception:
            pass

    # 2. Consultar procesos gráficos activos en segundo plano como respaldo (ej. steamwebhelper en primer plano)
    try:
        ps_out = subprocess.check_output(["ps", "-eo", "comm,state"], text=True, timeout=0.3).lower()
        info.append(ps_out)
    except Exception:
        pass

    return "\n".join(info)

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/back":
            cfg = load_config()
            action = cfg.get("global", "universal")
            ctx = get_active_context()

            # Comprobar si alguna app con regla propia tiene ventana activa en Xwayland
            x_part = ctx.split("comm")[0]
            matched = False
            for pattern, mapped in cfg.get("apps", {}).items():
                if pattern.lower() in x_part:
                    action = mapped
                    matched = True
                    break

            # Si no hubo ventana X11 enfocada, comprobar procesos activos específicos (como steamwebhelper)
            if not matched:
                for pattern, mapped in cfg.get("apps", {}).items():
                    p = pattern.lower()
                    if p == "steam" and "steamwebhelper" in ctx:
                        action = mapped
                        break

            keys = PRESETS.get(action, PRESETS["universal"])
            env = os.environ.copy()
            env["YDOTOOL_SOCKET"] = "/run/ydotool.socket"
            subprocess.Popen(["ydotool", "key"] + keys, env=env)

        self.send_response(200)
        self.end_headers()
    def log_message(self, *args):
        pass

http.server.HTTPServer(("127.0.0.1", 18923), Handler).serve_forever()
