#!/usr/bin/env python3
"""Shared configuration and KWin compactor service helpers for Gestor de Apps V60."""

import configparser
import copy
import glob
import json
import os
import shutil
import socket
import subprocess

CFG_PATH = os.path.expanduser("~/.config/v60-phoc.json")
KWINRULES_PATH = os.path.expanduser("~/.config/kwinrulesrc")
USER_APPS_DIR = os.path.expanduser("~/.local/share/applications")
DESKTOP_BACKUP_DIR = os.path.expanduser("~/.config/v60-phoc-backups")
EXEC_WRAPPER = "/usr/local/bin/v60-phoc-exec"
OVERRIDE_MARKER = "# X-V60-Phoc-Override=true"
MOBILE_NATIVE_PREFIXES = (
    "v60-", "sm.puri.", "org.kde.plasma.", "org.kde.qmlkonsole",
    "org.kde.kinfocenter", "org.gnome.settings", "org.mobian.",
)
SOCK_PATH = f"/run/user/{os.getuid()}/v60-phoc-fit.sock"
SERVICE_NAME = "v60-phoc-fit.service"
SCRIPT_NAME = "v60phocfit"

DEFAULT_CFG = {
    "global": False,
    "enabled_apps": [],
    "disabled_apps": [],
}


def session_env():
    env = dict(os.environ)
    uid = os.getuid()
    env.setdefault("XDG_RUNTIME_DIR", f"/run/user/{uid}")
    env.setdefault("WAYLAND_DISPLAY", "wayland-0")
    env.setdefault("DBUS_SESSION_BUS_ADDRESS", f"unix:path=/run/user/{uid}/bus")
    if env.get("QT_QPA_PLATFORM") == "offscreen":
        env["QT_QPA_PLATFORM"] = "wayland"
    return env


def normalize_app_key(raw: str) -> str:
    s = (raw or "").strip().lower()
    if s.endswith(".desktop"):
        s = s[:-8]
    return s


def _clean_app_list(raw_list):
    seen = set()
    out = []
    if isinstance(raw_list, list):
        for item in raw_list:
            k = normalize_app_key(str(item))
            if k and k not in seen:
                seen.add(k)
                out.append(k)
    return sorted(out)


def normalize_cfg(raw):
    cfg = copy.deepcopy(DEFAULT_CFG)
    if not isinstance(raw, dict):
        return cfg
    if "global" in raw:
        cfg["global"] = bool(raw.get("global", False))
    elif "enabled" in raw:
        cfg["global"] = bool(raw.get("enabled", False))
    cfg["enabled_apps"] = _clean_app_list(raw.get("enabled_apps"))
    disabled = _clean_app_list(raw.get("disabled_apps"))
    seen = set(disabled)
    # Migrate any old "free" per-app rules into disabled_apps cleanly
    raw_rules = raw.get("rules")
    if isinstance(raw_rules, dict):
        for k, v in raw_rules.items():
            if isinstance(v, dict) and v.get("mode") == "free":
                nk = normalize_app_key(str(k))
                if nk and nk not in seen:
                    seen.add(nk)
                    disabled.append(nk)
    cfg["disabled_apps"] = sorted(disabled)
    return cfg


def load_cfg():
    if not os.path.exists(CFG_PATH):
        cfg = copy.deepcopy(DEFAULT_CFG)
        save_cfg(cfg)
        return cfg
    try:
        with open(CFG_PATH, "r", encoding="utf-8") as f:
            return normalize_cfg(json.load(f))
    except Exception:
        return copy.deepcopy(DEFAULT_CFG)


def save_cfg(cfg):
    norm = normalize_cfg(cfg)
    os.makedirs(os.path.dirname(CFG_PATH), exist_ok=True)
    tmp = CFG_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(norm, f, indent=2)
    os.replace(tmp, CFG_PATH)
    return norm


def _app_keys(app_id: str):
    n = normalize_app_key(app_id)
    if not n:
        return []
    keys = [n]
    if "." in n:
        keys.append(n.split(".")[-1])
    return keys


def is_compactor_active(cfg) -> bool:
    return bool(cfg.get("global", False)) or bool(cfg.get("enabled_apps"))


def is_app_fit_enabled(cfg, app_id: str) -> bool:
    keys = _app_keys(app_id)
    if bool(cfg.get("global", False)):
        dis = set(cfg.get("disabled_apps") or [])
        return not any(k in dis for k in keys)
    en = set(cfg.get("enabled_apps") or [])
    return any(k in en for k in keys)


def is_any_candidate_enabled(cfg, candidates) -> bool:
    if bool(cfg.get("global", False)):
        dis = set(cfg.get("disabled_apps") or [])
        for cand in candidates:
            if any(k in dis for k in _app_keys(cand)):
                return False
        return True
    en = set(cfg.get("enabled_apps") or [])
    for cand in candidates:
        if any(k in en for k in _app_keys(cand)):
            return True
    return False


def set_global_fit(cfg, global_on: bool):
    cfg["global"] = bool(global_on)
    cfg["enabled_apps"] = []
    cfg["disabled_apps"] = []
    return save_cfg(cfg)


def set_app_fit_enabled(cfg, app_id: str, enabled: bool):
    keys = set(_app_keys(app_id))
    en = [x for x in (cfg.get("enabled_apps") or []) if x not in keys]
    dis = [x for x in (cfg.get("disabled_apps") or []) if x not in keys]
    k = normalize_app_key(app_id)
    if bool(cfg.get("global", False)):
        if not enabled and k:
            dis.append(k)
    else:
        if enabled and k:
            en.append(k)
    cfg["enabled_apps"] = sorted(set(en))
    cfg["disabled_apps"] = sorted(set(dis))
    return save_cfg(cfg)


def _apply_fit_rule_fields(sec: dict, desc: str, enabled: bool):
    sec["Description"] = desc
    sec["types"] = "1"
    if enabled:
        sec["ignoregeometry"] = "true"
        sec["ignoregeometryrule"] = "2"
        sec["minsize"] = "100,100"
        sec["minsizerule"] = "2"
        sec["strictgeometry"] = "false"
        sec["strictgeometryrule"] = "2"
        sec["maximizehoriz"] = "true"
        sec["maximizehorizrule"] = "2"
        sec["maximizevert"] = "true"
        sec["maximizevertrule"] = "2"
    else:
        sec["ignoregeometry"] = "false"
        sec["ignoregeometryrule"] = "2"
        sec["strictgeometry"] = "true"
        sec["strictgeometryrule"] = "2"


def sync_kwin_rules(cfg):
    """Sync per-app/global window-compactor KWin rules without changing display scale."""
    cp = configparser.ConfigParser(interpolation=None)
    cp.optionxform = str
    if os.path.exists(KWINRULES_PATH):
        try:
            cp.read(KWINRULES_PATH, encoding="utf-8")
        except Exception:
            cp.clear()

    kept_rules = []
    raw_list = [x.strip() for x in cp.get("General", "rules", fallback="").split(",") if x.strip()]
    for rid in raw_list:
        if cp.has_section(rid):
            desc = cp.get(rid, "Description", fallback="")
            if not desc.startswith("v60-phoc:"):
                kept_rules.append((rid, dict(cp.items(rid))))

    new_rules = []
    if is_compactor_active(cfg):
        if bool(cfg.get("global", False)):
            for app_k in (cfg.get("disabled_apps") or []):
                tok = app_k.split(".")[-1]
                if not tok:
                    continue
                s1 = {"desktopfile": tok, "desktopfilematch": "2"}
                _apply_fit_rule_fields(s1, f"v60-phoc:dis-desk:{tok}", False)
                new_rules.append((f"v60phoc_dd_{len(new_rules)}", s1))
                s2 = {"wmclass": tok, "wmclassmatch": "2"}
                _apply_fit_rule_fields(s2, f"v60-phoc:dis-wm:{tok}", False)
                new_rules.append((f"v60phoc_dw_{len(new_rules)}", s2))
            sg = {}
            _apply_fit_rule_fields(sg, "v60-phoc:global", True)
            new_rules.append(("v60phoc_global", sg))
        else:
            for app_k in (cfg.get("enabled_apps") or []):
                tok = app_k.split(".")[-1]
                if not tok:
                    continue
                s1 = {"desktopfile": tok, "desktopfilematch": "2"}
                _apply_fit_rule_fields(s1, f"v60-phoc:en-desk:{tok}", True)
                new_rules.append((f"v60phoc_ed_{len(new_rules)}", s1))
                s2 = {"wmclass": tok, "wmclassmatch": "2"}
                _apply_fit_rule_fields(s2, f"v60-phoc:en-wm:{tok}", True)
                new_rules.append((f"v60phoc_ew_{len(new_rules)}", s2))

    out = configparser.ConfigParser(interpolation=None)
    out.optionxform = str
    all_items = kept_rules + new_rules
    out["General"] = {
        "count": str(len(all_items)),
        "rules": ",".join(rid for rid, _ in all_items),
    }
    for rid, fields in all_items:
        out[rid] = fields

    os.makedirs(os.path.dirname(KWINRULES_PATH), exist_ok=True)
    tmp = KWINRULES_PATH + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        out.write(f, space_around_delimiters=False)
    os.replace(tmp, KWINRULES_PATH)

    subprocess.run(
        ["qdbus6", "org.kde.KWin", "/KWin", "reconfigure"],
        env=session_env(),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=2.0,
    )


def _desktop_sources():
    sources = {}
    search_dirs = [
        "/usr/share/applications",
        "/var/lib/flatpak/exports/share/applications",
        os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
        USER_APPS_DIR,
        DESKTOP_BACKUP_DIR,
    ]
    for d in search_dirs:
        if not os.path.isdir(d):
            continue
        for p in glob.glob(os.path.join(d, "*.desktop")):
            fn = os.path.basename(p)
            aid = normalize_app_key(fn)
            if not aid:
                continue
            try:
                with open(p, "r", encoding="utf-8", errors="ignore") as f:
                    first = f.readline().strip()
                if first == OVERRIDE_MARKER:
                    continue
            except OSError:
                continue
            sources[aid] = (fn, p)
    return sources


def _wrap_desktop_text(raw: str, app_id: str) -> str:
    out = [OVERRIDE_MARKER]
    for line in raw.splitlines():
        if line.strip() == OVERRIDE_MARKER:
            continue
        if line.strip().lower() == "dbusactivatable=true":
            out.append("DBusActivatable=false")
        elif line.startswith("Exec="):
            cmd = line[5:].strip()
            if cmd and EXEC_WRAPPER not in cmd:
                out.append(f"Exec={EXEC_WRAPPER} {app_id} {cmd}")
            else:
                out.append(line)
        else:
            out.append(line)
    return "\n".join(out) + "\n"


def sync_desktop_overrides(cfg):
    """Apply or restore per-app scale launch wrappers in ~/.local/share/applications."""
    os.makedirs(USER_APPS_DIR, exist_ok=True)
    os.makedirs(DESKTOP_BACKUP_DIR, exist_ok=True)
    sources = _desktop_sources()
    global_on = bool(cfg.get("global", False))

    want_ids = set()
    for aid in sources:
        if not is_app_fit_enabled(cfg, aid):
            continue
        if global_on and aid.startswith(MOBILE_NATIVE_PREFIXES):
            continue
        want_ids.add(aid)

    changed = False
    # 1. Remove overrides (and restore user backups) for apps no longer enabled
    for p in glob.glob(os.path.join(USER_APPS_DIR, "*.desktop")):
        fn = os.path.basename(p)
        aid = normalize_app_key(fn)
        try:
            with open(p, "r", encoding="utf-8", errors="ignore") as f:
                is_ovr = f.readline().strip() == OVERRIDE_MARKER
        except OSError:
            continue
        if is_ovr and aid not in want_ids:
            bkp = os.path.join(DESKTOP_BACKUP_DIR, fn)
            if os.path.exists(bkp):
                shutil.move(bkp, p)
            else:
                os.remove(p)
            changed = True

    # 2. Write overrides for wanted apps
    for aid in sorted(want_ids):
        fn, src_path = sources[aid]
        dst = os.path.join(USER_APPS_DIR, fn)
        bkp = os.path.join(DESKTOP_BACKUP_DIR, fn)
        if os.path.exists(dst):
            try:
                with open(dst, "r", encoding="utf-8", errors="ignore") as f:
                    is_ovr = f.readline().strip() == OVERRIDE_MARKER
                if not is_ovr and not os.path.exists(bkp):
                    shutil.copy2(dst, bkp)
                    src_path = bkp
            except OSError:
                pass
        try:
            with open(src_path, "r", encoding="utf-8", errors="ignore") as f:
                raw = f.read()
            if "NoDisplay=true" in raw or "Hidden=true" in raw:
                continue
            wrapped = _wrap_desktop_text(raw, aid)
            prev = ""
            if os.path.exists(dst):
                with open(dst, "r", encoding="utf-8", errors="ignore") as f:
                    prev = f.read()
            if wrapped != prev:
                with open(dst, "w", encoding="utf-8") as f:
                    f.write(wrapped)
                changed = True
        except OSError:
            pass

    if changed:
        env = session_env()
        for tool_cmd in (["update-desktop-database", USER_APPS_DIR], ["kbuildsycoca6"]):
            if shutil.which(tool_cmd[0]):
                subprocess.Popen(tool_cmd, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def send_ctl(cmd: str, timeout: float = 0.8) -> str:
    if not os.path.exists(SOCK_PATH):
        return ""
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(timeout)
            s.connect(SOCK_PATH)
            s.sendall((cmd.strip() + "\n").encode("utf-8"))
            return s.recv(256).decode("utf-8", errors="ignore").strip()
    except OSError:
        return ""


def is_daemon_running() -> bool:
    return send_ctl("ping", timeout=0.35) == "pong"
