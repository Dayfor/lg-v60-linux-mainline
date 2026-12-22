#!/usr/bin/env python3
"""Virtual Xbox 360 / Keyboard-Mouse uinput engine, profiles, and utilities for V60 Hub."""

import copy
import fcntl
import glob
import json
import os
import shutil
import socket
import struct
import subprocess
import time
import urllib.request

CFG_PATH = os.path.expanduser("~/.config/v60-float-hub.json")
NAV_CFG_PATH = os.path.expanduser("~/.config/v60-nav-back.json")
SOCK_PATH = f"/run/user/{os.getuid()}/v60-float-hub.sock"
APP_SOCK_PATH = f"/run/user/{os.getuid()}/v60-float-hub-app.sock"

# Linux input/uinput ioctl & event constants
EV_SYN = 0x00
EV_KEY = 0x01
EV_REL = 0x02
EV_ABS = 0x03
SYN_REPORT = 0x00

REL_X = 0x00
REL_Y = 0x01
REL_WHEEL = 0x08

ABS_X = 0x00
ABS_Y = 0x01
ABS_Z = 0x02
ABS_RX = 0x03
ABS_RY = 0x04
ABS_RZ = 0x05
ABS_HAT0X = 0x10
ABS_HAT0Y = 0x11

UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502
UI_SET_EVBIT = 0x40045564
UI_SET_KEYBIT = 0x40045565
UI_SET_RELBIT = 0x40045566
UI_SET_ABSBIT = 0x40045567

BUS_USB = 0x03

# Standard Xbox 360 gamepad button codes (linux/input-event-codes.h)
XBOX_BTNS = {
    "A":      0x130,  # BTN_SOUTH
    "B":      0x131,  # BTN_EAST
    "X":      0x133,  # BTN_NORTH
    "Y":      0x134,  # BTN_WEST
    "LB":     0x136,  # BTN_TL
    "RB":     0x137,  # BTN_TR
    "SELECT": 0x13A,  # BTN_SELECT
    "START":  0x13B,  # BTN_START
    "MODE":   0x13C,  # BTN_MODE
    "L3":     0x13D,  # BTN_THUMBL
    "R3":     0x13E,  # BTN_THUMBR
}

# Keyboard & mouse evdev keycodes
KEY_MAP = {
    "esc": 1, "1": 2, "2": 3, "3": 4, "4": 5, "5": 6, "6": 7, "7": 8, "8": 9, "9": 10, "0": 11,
    "backspace": 14, "tab": 15, "q": 16, "w": 17, "e": 18, "r": 19, "t": 20, "y": 21, "u": 22, "i": 23,
    "o": 24, "p": 25, "enter": 28, "ctrl": 29, "a": 30, "s": 31, "d": 32, "f": 33, "g": 34, "h": 35,
    "j": 36, "k": 37, "l": 38, "shift": 42, "z": 44, "x": 45, "c": 46, "v": 47, "b": 48, "n": 49, "m": 50,
    "alt": 56, "space": 57,
    "f1": 59, "f2": 60, "f3": 61, "f4": 62, "f5": 63, "f6": 64,
    "f7": 65, "f8": 66, "f9": 67, "f10": 68, "f11": 87, "f12": 88,
    "up": 103, "left": 105, "right": 106, "down": 108, "del": 111, "back": 158,
    "mleft": 0x110, "mright": 0x111, "mmiddle": 0x112,
}

BINDING_OPTIONS = [
    ("xbox:A",      "Xbox: Botón A"),
    ("xbox:B",      "Xbox: Botón B"),
    ("xbox:X",      "Xbox: Botón X"),
    ("xbox:Y",      "Xbox: Botón Y"),
    ("xbox:LB",     "Xbox: Gatillo LB"),
    ("xbox:RB",     "Xbox: Gatillo RB"),
    ("xbox:LT",     "Xbox: Gatillo LT (Analógico)"),
    ("xbox:RT",     "Xbox: Gatillo RT (Analógico)"),
    ("xbox:START",  "Xbox: Start / Menú"),
    ("xbox:SELECT", "Xbox: Select / Back"),
    ("xbox:L3",     "Xbox: Click Stick Izq (L3)"),
    ("xbox:R3",     "Xbox: Click Stick Der (R3)"),
    ("xbox:MODE",   "Xbox: Botón Guía"),
    ("mouse:mleft",  "Ratón: Clic Izquierdo"),
    ("mouse:mright", "Ratón: Clic Derecho"),
    ("key:space",   "Tecla: Espacio (Saltar)"),
    ("key:shift",   "Tecla: Shift (Correr)"),
    ("key:ctrl",    "Tecla: Ctrl (Agacharse)"),
    ("key:e",       "Tecla: E (Interactuar)"),
    ("key:r",       "Tecla: R (Recargar)"),
    ("key:f",       "Tecla: F (Usar)"),
    ("key:q",       "Tecla: Q"),
    ("key:c",       "Tecla: C"),
    ("key:esc",     "Tecla: Escape"),
    ("key:enter",   "Tecla: Enter"),
    ("key:tab",     "Tecla: Tab"),
    ("key:1",       "Tecla: 1"),
    ("key:2",       "Tecla: 2"),
    ("key:3",       "Tecla: 3"),
    ("key:4",       "Tecla: 4"),
    ("key:w",       "Tecla W"),
    ("key:a",       "Tecla A"),
    ("key:s",       "Tecla S"),
    ("key:d",       "Tecla D"),
    ("key:up",      "Flecha Arriba"),
    ("key:down",    "Flecha Abajo"),
    ("key:left",    "Flecha Izquierda"),
    ("key:right",   "Flecha Derecha"),
    ("key:f1",      "Tecla: F1"),
    ("key:f5",      "Tecla: F5"),
    ("key:f11",     "F11 (Pant. completa)"),
    ("combo:alt+tab",   "Atajo: Alt + Tab"),
    ("combo:alt+enter", "Atajo: Alt + Enter"),
    ("combo:alt+f4",    "Atajo: Alt + F4"),
]
BINDING_LABELS = dict(BINDING_OPTIONS)

STICK_BINDINGS = [
    ("xbox:lstick", "Stick Izquierdo Xbox"),
    ("xbox:rstick", "Stick Derecho Xbox"),
    ("kbd:wasd",    "Teclado W / A / S / D"),
    ("kbd:arrows",  "Teclado Flechas"),
    ("mouse:cam",   "Ratón Cámara (FPS)"),
]

DPAD_BINDINGS = [
    ("xbox:dpad",   "Cruceta Xbox (D-Pad)"),
    ("kbd:arrows",  "Teclado Flechas"),
    ("kbd:wasd",    "Teclado W / A / S / D"),
]


class VirtualGamepad:
    """Emulates a Microsoft X-Box 360 Controller via /dev/uinput."""

    def __init__(self):
        self.fd = None
        self._hat_x = 0
        self._hat_y = 0

    def ensure_open(self):
        if self.fd is not None:
            return True
        if not os.path.exists("/dev/uinput"):
            return False
        try:
            fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
        except OSError:
            return False
        try:
            fcntl.ioctl(fd, UI_SET_EVBIT, EV_SYN)
            fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
            fcntl.ioctl(fd, UI_SET_EVBIT, EV_ABS)
            for code in XBOX_BTNS.values():
                fcntl.ioctl(fd, UI_SET_KEYBIT, code)
            axes = [ABS_X, ABS_Y, ABS_Z, ABS_RX, ABS_RY, ABS_RZ, ABS_HAT0X, ABS_HAT0Y]
            for ax in axes:
                fcntl.ioctl(fd, UI_SET_ABSBIT, ax)

            # struct uinput_user_dev: 80s + 4H + i + 64i*4 (absmax, absmin, absfuzz, absflat)
            absmax = [0] * 64
            absmin = [0] * 64
            absfuzz = [0] * 64
            absflat = [0] * 64
            for ax in (ABS_X, ABS_Y, ABS_RX, ABS_RY):
                absmin[ax] = -32768
                absmax[ax] = 32767
                absfuzz[ax] = 16
                absflat[ax] = 128
            for ax in (ABS_Z, ABS_RZ):
                absmin[ax] = 0
                absmax[ax] = 255
            for ax in (ABS_HAT0X, ABS_HAT0Y):
                absmin[ax] = -1
                absmax[ax] = 1

            hdr = struct.pack(
                "80sHHHHi",
                b"Microsoft X-Box 360 pad",
                BUS_USB, 0x045E, 0x028E, 0x0114, 0,
            )
            payload = hdr + struct.pack("64i", *absmax) + struct.pack("64i", *absmin) + struct.pack("64i", *absfuzz) + struct.pack("64i", *absflat)
            os.write(fd, payload)
            fcntl.ioctl(fd, UI_DEV_CREATE)
            self.fd = fd
            return True
        except Exception:
            try:
                os.close(fd)
            except OSError:
                pass
            return False

    def close(self):
        if self.fd is not None:
            try:
                fcntl.ioctl(self.fd, UI_DEV_DESTROY)
            except OSError:
                pass
            try:
                os.close(self.fd)
            except OSError:
                pass
            self.fd = None

    def _emit(self, events):
        if not self.ensure_open():
            return
        now = time.time()
        sec = int(now)
        usec = int((now - sec) * 1_000_000)
        buf = bytearray()
        for etype, ecode, eval_ in events:
            buf += struct.pack("llHHi", sec, usec, etype, ecode, int(eval_))
        buf += struct.pack("llHHi", sec, usec, EV_SYN, SYN_REPORT, 0)
        try:
            os.write(self.fd, bytes(buf))
        except OSError:
            pass

    def set_button(self, btn_name, pressed):
        code = XBOX_BTNS.get(btn_name)
        if code is not None:
            self._emit([(EV_KEY, code, 1 if pressed else 0)])

    def set_trigger(self, trig_name, val_0_255):
        ax = ABS_Z if trig_name == "LT" else ABS_RZ
        self._emit([(EV_ABS, ax, clamp(int(val_0_255), 0, 255))])

    def set_stick(self, which, nx, ny):
        # nx, ny in -1.0 .. 1.0
        vx = clamp(int(round(nx * 32767)), -32768, 32767)
        vy = clamp(int(round(ny * 32767)), -32768, 32767)
        if which == "lstick":
            self._emit([(EV_ABS, ABS_X, vx), (EV_ABS, ABS_Y, vy)])
        else:
            self._emit([(EV_ABS, ABS_RX, vx), (EV_ABS, ABS_RY, vy)])

    def set_hat(self, hx, hy):
        hx = clamp(int(hx), -1, 1)
        hy = clamp(int(hy), -1, 1)
        if hx != self._hat_x or hy != self._hat_y:
            self._hat_x, self._hat_y = hx, hy
            self._emit([(EV_ABS, ABS_HAT0X, hx), (EV_ABS, ABS_HAT0Y, hy)])


class VirtualKbdMouse:
    """Low-latency virtual keyboard & relative mouse via /dev/uinput."""

    def __init__(self):
        self.fd = None
        self._held = set()

    def ensure_open(self):
        if self.fd is not None:
            return True
        if not os.path.exists("/dev/uinput"):
            return False
        try:
            fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
        except OSError:
            return False
        try:
            fcntl.ioctl(fd, UI_SET_EVBIT, EV_SYN)
            fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
            fcntl.ioctl(fd, UI_SET_EVBIT, EV_REL)
            for code in set(KEY_MAP.values()):
                fcntl.ioctl(fd, UI_SET_KEYBIT, code)
            for r in (REL_X, REL_Y, REL_WHEEL):
                fcntl.ioctl(fd, UI_SET_RELBIT, r)

            hdr = struct.pack(
                "80sHHHHi",
                b"V60 Virtual Gamepad KbdMouse",
                BUS_USB, 0x1D6B, 0x0104, 0x0001, 0,
            )
            payload = hdr + (b"\x00" * (64 * 4 * 4))
            os.write(fd, payload)
            fcntl.ioctl(fd, UI_DEV_CREATE)
            self.fd = fd
            return True
        except Exception:
            try:
                os.close(fd)
            except OSError:
                pass
            return False

    def close(self):
        if self.fd is not None:
            self.release_all()
            try:
                fcntl.ioctl(self.fd, UI_DEV_DESTROY)
            except OSError:
                pass
            try:
                os.close(self.fd)
            except OSError:
                pass
            self.fd = None

    def _emit(self, events):
        if not self.ensure_open():
            return
        now = time.time()
        sec = int(now)
        usec = int((now - sec) * 1_000_000)
        buf = bytearray()
        for etype, ecode, eval_ in events:
            buf += struct.pack("llHHi", sec, usec, etype, ecode, int(eval_))
        buf += struct.pack("llHHi", sec, usec, EV_SYN, SYN_REPORT, 0)
        try:
            os.write(self.fd, bytes(buf))
        except OSError:
            pass

    def set_key(self, key_name, pressed):
        code = KEY_MAP.get(key_name)
        if code is None:
            return
        if pressed and code not in self._held:
            self._held.add(code)
            self._emit([(EV_KEY, code, 1)])
        elif not pressed and code in self._held:
            self._held.discard(code)
            self._emit([(EV_KEY, code, 0)])

    def tap_keys(self, key_names):
        evs = []
        for kn in key_names:
            c = KEY_MAP.get(kn)
            if c is not None:
                evs.append((EV_KEY, c, 1))
        for kn in reversed(key_names):
            c = KEY_MAP.get(kn)
            if c is not None:
                evs.append((EV_KEY, c, 0))
        if evs:
            self._emit(evs)

    def move_rel(self, dx, dy):
        dx = int(round(dx))
        dy = int(round(dy))
        if dx or dy:
            self._emit([(EV_REL, REL_X, dx), (EV_REL, REL_Y, dy)])

    def release_all(self):
        if not self._held:
            return
        evs = [(EV_KEY, c, 0) for c in list(self._held)]
        self._held.clear()
        self._emit(evs)


def _ctrl(cid, kind, label, bind, xp, yp, size=54, opacity=0.45, color="#0A84FF"):
    return {
        "id": cid,
        "kind": kind,
        "label": label,
        "bind": bind,
        "xp": xp,
        "yp": yp,
        "size": size,
        "opacity": opacity,
        "color": color,
    }


BUILTIN_PROFILES = {
    "xbox": {
        "name": "Xbox Completo",
        "mode": "xbox",
        "controls": [
            _ctrl("ls",  "lstick", "LS",  "xbox:lstick", 0.16, 0.68, 114, 0.42, "#5AC8FA"),
            _ctrl("dp",  "dpad",   "D",   "xbox:dpad",   0.34, 0.80, 94,  0.42, "#A0A8B8"),
            _ctrl("rs",  "rstick", "RS",  "xbox:rstick", 0.70, 0.78, 104, 0.42, "#5AC8FA"),
            _ctrl("a",   "button", "A",   "xbox:A",      0.86, 0.68, 52,  0.48, "#30D158"),
            _ctrl("b",   "button", "B",   "xbox:B",      0.92, 0.56, 52,  0.48, "#FF453A"),
            _ctrl("x",   "button", "X",   "xbox:X",      0.79, 0.56, 52,  0.48, "#0A84FF"),
            _ctrl("y",   "button", "Y",   "xbox:Y",      0.86, 0.44, 52,  0.48, "#FF9F0A"),
            _ctrl("lb",  "button", "LB",  "xbox:LB",     0.12, 0.27, 52,  0.44, "#64D2FF"),
            _ctrl("lt",  "button", "LT",  "xbox:LT",     0.12, 0.14, 54,  0.44, "#0A84FF"),
            _ctrl("rb",  "button", "RB",  "xbox:RB",     0.88, 0.27, 52,  0.44, "#64D2FF"),
            _ctrl("rt",  "button", "RT",  "xbox:RT",     0.88, 0.14, 54,  0.44, "#0A84FF"),
            _ctrl("l3",  "button", "L3",  "xbox:L3",     0.12, 0.42, 46,  0.42, "#BF5AF2"),
            _ctrl("r3",  "button", "R3",  "xbox:R3",     0.88, 0.86, 46,  0.42, "#BF5AF2"),
            _ctrl("sel", "button", "SEL", "xbox:SELECT", 0.40, 0.14, 44,  0.40, "#A0A8B8"),
            _ctrl("st",  "button", "STR", "xbox:START",  0.60, 0.14, 44,  0.40, "#A0A8B8"),
        ],
    },
    "fps": {
        "name": "Shooter / FPS",
        "mode": "hybrid",
        "controls": [
            _ctrl("ls",   "lstick", "WASD", "kbd:wasd",     0.16, 0.68, 114, 0.42, "#5AC8FA"),
            _ctrl("cam",  "rstick", "CAM",  "mouse:cam",    0.70, 0.70, 108, 0.40, "#BF5AF2"),
            _ctrl("fire", "button", "FIRE", "mouse:mleft",  0.88, 0.56, 60,  0.50, "#FF453A"),
            _ctrl("aim",  "button", "AIM",  "mouse:mright", 0.88, 0.36, 52,  0.46, "#FF9F0A"),
            _ctrl("jmp",  "button", "JMP",  "key:space",    0.86, 0.78, 52,  0.48, "#30D158"),
            _ctrl("rel",  "button", "R",    "key:r",        0.75, 0.44, 46,  0.44, "#0A84FF"),
            _ctrl("crh",  "button", "C",    "key:c",        0.75, 0.86, 46,  0.44, "#64D2FF"),
            _ctrl("run",  "button", "SHFT", "key:shift",    0.13, 0.34, 48,  0.44, "#FF9F0A"),
            _ctrl("esc",  "button", "ESC",  "key:esc",      0.50, 0.13, 44,  0.40, "#A0A8B8"),
        ],
    },
    "retro": {
        "name": "Retro / Arcade",
        "mode": "xbox",
        "controls": [
            _ctrl("dp",  "dpad",   "D",   "xbox:dpad",   0.18, 0.66, 116, 0.46, "#A0A8B8"),
            _ctrl("a",   "button", "A",   "xbox:A",      0.86, 0.68, 56,  0.50, "#30D158"),
            _ctrl("b",   "button", "B",   "xbox:B",      0.92, 0.54, 56,  0.50, "#FF453A"),
            _ctrl("x",   "button", "X",   "xbox:X",      0.77, 0.56, 56,  0.50, "#0A84FF"),
            _ctrl("y",   "button", "Y",   "xbox:Y",      0.84, 0.42, 56,  0.50, "#FF9F0A"),
            _ctrl("lb",  "button", "L",   "xbox:LB",     0.12, 0.22, 54,  0.44, "#64D2FF"),
            _ctrl("rb",  "button", "R",   "xbox:RB",     0.88, 0.22, 54,  0.44, "#64D2FF"),
            _ctrl("sel", "button", "SEL", "xbox:SELECT", 0.41, 0.86, 46,  0.42, "#A0A8B8"),
            _ctrl("st",  "button", "STR", "xbox:START",  0.59, 0.86, 46,  0.42, "#A0A8B8"),
        ],
    },
    "minimal": {
        "name": "Teclado Rápido",
        "mode": "kbd",
        "controls": [
            _ctrl("ls",  "lstick", "WASD", "kbd:wasd",  0.17, 0.68, 108, 0.42, "#5AC8FA"),
            _ctrl("spc", "button", "SPC",  "key:space", 0.88, 0.68, 56,  0.48, "#30D158"),
            _ctrl("e",   "button", "E",    "key:e",     0.86, 0.48, 52,  0.46, "#0A84FF"),
            _ctrl("ent", "button", "ENT",  "key:enter", 0.75, 0.60, 50,  0.46, "#FF9F0A"),
            _ctrl("esc", "button", "ESC",  "key:esc",   0.88, 0.26, 46,  0.44, "#FF453A"),
        ],
    },
}

BUTTON_STYLES = [
    ("white_glass",  "Blanco Transparente"),
    ("minimal_wire", "Solo Borde Fino"),
    ("dark_glass",   "Cristal Ahumado"),
    ("xbox_color",   "Colores Xbox"),
    ("cyan_neon",    "Neón Cian"),
]
STYLE_LABELS = dict(BUTTON_STYLES)

GRID_STEPS = (0.025, 0.05, 0.10)

DEFAULT_CFG = {
    "active_profile": "xbox",
    "control_style": "white_glass",
    "global_opacity": 0.45,
    "controls_visible": True,
    "edit_mode": False,
    "snap_grid": True,
    "grid_step": 0.05,
    "show_hud": True,
    "hud_detail": "compact",
    "haptic": True,
    "deadzone": 0.14,
    "cam_sens": 14.0,
    "trigger_xp": 0.50,
    "trigger_yp": 0.03,
    "profiles": copy.deepcopy(BUILTIN_PROFILES),
}


def clamp(val, lo, hi):
    return max(lo, min(hi, val))


def _cfloat(val, lo, hi, default):
    try:
        return clamp(float(val), lo, hi)
    except Exception:
        return default


def _cint(val, lo, hi, default):
    try:
        return clamp(int(val), lo, hi)
    except Exception:
        return default


def normalize_control(raw, idx=0):
    if not isinstance(raw, dict):
        raw = {}
    kind = str(raw.get("kind", "button")).lower()
    if kind not in ("lstick", "rstick", "dpad", "button"):
        kind = "button"
    bind = str(raw.get("bind", "xbox:A"))
    color = str(raw.get("color", "#0A84FF"))
    if not color.startswith("#") or len(color) not in (4, 7):
        color = "#0A84FF"
    return {
        "id": str(raw.get("id", f"c{idx}")),
        "kind": kind,
        "label": (str(raw.get("label", f"B{idx + 1}")).strip() or f"B{idx + 1}")[:6],
        "bind": bind,
        "xp": round(_cfloat(raw.get("xp"), 0.04, 0.96, 0.50), 4),
        "yp": round(_cfloat(raw.get("yp"), 0.06, 0.94, 0.50), 4),
        "size": _cint(raw.get("size"), 36, 150, 96 if kind != "button" else 54),
        "opacity": round(_cfloat(raw.get("opacity"), 0.20, 0.95, 0.65), 2),
        "color": color,
    }


def normalize_cfg(raw):
    cfg = copy.deepcopy(DEFAULT_CFG)
    if not isinstance(raw, dict):
        return cfg

    # If coming from old non-gamepad schema, reset cleanly to new gamepad defaults
    profs = raw.get("profiles")
    if isinstance(profs, dict) and profs:
        clean_profs = {}
        for pid, pdata in profs.items():
            if not isinstance(pdata, dict):
                continue
            pmode = str(pdata.get("mode", "xbox")).lower()
            if pmode not in ("xbox", "kbd", "hybrid"):
                pmode = "xbox"
            ctrls = [normalize_control(c, i) for i, c in enumerate((pdata.get("controls") or [])[:24])]
            clean_profs[str(pid)] = {
                "name": str(pdata.get("name", pid))[:24],
                "mode": pmode,
                "controls": ctrls,
            }
        if clean_profs:
            cfg["profiles"] = clean_profs

    # Ensure built-in fallback if profile missing
    for bid, bval in BUILTIN_PROFILES.items():
        if bid not in cfg["profiles"]:
            cfg["profiles"][bid] = copy.deepcopy(bval)

    ap = str(raw.get("active_profile", "xbox"))
    cfg["active_profile"] = ap if ap in cfg["profiles"] else "xbox"
    cs = str(raw.get("control_style", "white_glass"))
    cfg["control_style"] = cs if cs in STYLE_LABELS else "white_glass"
    cfg["global_opacity"] = round(_cfloat(raw.get("global_opacity"), 0.15, 0.95, 0.45), 2)
    cfg["controls_visible"] = bool(raw.get("controls_visible", True))
    cfg["edit_mode"] = bool(raw.get("edit_mode", False))
    cfg["snap_grid"] = bool(raw.get("snap_grid", True))
    gs = _cfloat(raw.get("grid_step"), 0.02, 0.12, 0.05)
    cfg["grid_step"] = min(GRID_STEPS, key=lambda s: abs(s - gs))
    cfg["show_hud"] = bool(raw.get("show_hud", True))
    hd = str(raw.get("hud_detail", "compact")).lower()
    cfg["hud_detail"] = hd if hd in ("compact", "full") else "compact"
    cfg["haptic"] = bool(raw.get("haptic", True))
    cfg["deadzone"] = round(_cfloat(raw.get("deadzone"), 0.04, 0.40, 0.14), 2)
    cfg["cam_sens"] = round(_cfloat(raw.get("cam_sens"), 4.0, 40.0, 14.0), 1)
    cfg["trigger_xp"] = round(_cfloat(raw.get("trigger_xp"), 0.04, 0.96, 0.50), 4)
    cfg["trigger_yp"] = round(_cfloat(raw.get("trigger_yp"), 0.015, 0.92, 0.03), 4)
    return cfg


def load_cfg():
    if not os.path.exists(CFG_PATH):
        cfg = copy.deepcopy(DEFAULT_CFG)
        save_cfg(cfg)
        return cfg
    try:
        with open(CFG_PATH, "r", encoding="utf-8") as f:
            raw = json.load(f)
        norm = normalize_cfg(raw)
        if not isinstance(raw, dict) or "profiles" not in raw:
            save_cfg(norm)
        return norm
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


def grid_lines(step=0.05):
    """Return normalized grid positions in (0, 1) tagged as center, quarter, or grid."""
    step = min(GRID_STEPS, key=lambda s: abs(s - float(step or 0.05)))
    lines = []
    idx = 1
    while True:
        val = round(idx * step, 4)
        if val >= 0.999:
            break
        if abs(val - 0.50) < 1e-4:
            kind = "center"
        elif abs(val - 0.25) < 1e-4 or abs(val - 0.75) < 1e-4:
            kind = "quarter"
        else:
            kind = "grid"
        lines.append((val, kind))
        idx += 1
    return lines


def _snap_axis(val, lo, hi, step, peer_vals):
    grid_v = clamp(round(val / step) * step, lo, hi)
    if abs(val - 0.50) <= max(0.016, step * 0.48):
        return 0.50
    best_peer = None
    best_dist = 0.012
    for pv in peer_vals:
        d = abs(val - pv)
        if d < best_dist:
            best_dist = d
            best_peer = pv
    if best_peer is not None and best_dist <= abs(val - grid_v):
        return round(clamp(best_peer, lo, hi), 4)
    return round(grid_v, 4)


def snap_position(nx, ny, cfg, controls=None, active_id=None, lo_x=0.05, hi_x=0.95, lo_y=0.06, hi_y=0.94):
    """Clamp and optionally snap normalized coordinates to the centering grid / siblings."""
    cx = clamp(float(nx), lo_x, hi_x)
    cy = clamp(float(ny), lo_y, hi_y)
    if not cfg.get("snap_grid", True):
        return round(cx, 4), round(cy, 4)
    step = min(GRID_STEPS, key=lambda s: abs(s - float(cfg.get("grid_step", 0.05))))
    peers = [c for c in (controls or []) if c.get("id") != active_id]
    sx = _snap_axis(cx, lo_x, hi_x, step, [c.get("xp", 0.5) for c in peers])
    sy = _snap_axis(cy, lo_y, hi_y, step, [c.get("yp", 0.5) for c in peers])
    return sx, sy


def alignment_guides(ctrl, controls):
    """Return alignment flags against screen center and sibling controls."""
    if not ctrl:
        return {"center_x": False, "center_y": False, "match_x": False, "match_y": False}
    xp = float(ctrl.get("xp", 0.5))
    yp = float(ctrl.get("yp", 0.5))
    cid = ctrl.get("id")
    peers = [c for c in (controls or []) if c.get("id") != cid]
    match_x = any(abs(float(c.get("xp", 0.5)) - xp) <= 0.004 for c in peers)
    match_y = any(abs(float(c.get("yp", 0.5)) - yp) <= 0.004 for c in peers)
    return {
        "center_x": abs(xp - 0.50) <= 0.004,
        "center_y": abs(yp - 0.50) <= 0.004,
        "match_x": match_x,
        "match_y": match_y,
    }


def session_env():
    env = dict(os.environ)
    uid = os.getuid()
    env.setdefault("XDG_RUNTIME_DIR", f"/run/user/{uid}")
    env.setdefault("WAYLAND_DISPLAY", "wayland-0")
    env.setdefault("DBUS_SESSION_BUS_ADDRESS", f"unix:path=/run/user/{uid}/bus")
    return env


def run_bg(cmd):
    subprocess.Popen(
        cmd,
        env=session_env(),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        stdin=subprocess.DEVNULL,
        start_new_session=True,
    )


def open_hub_app():
    """Raise existing config app window if open, else launch it in its own session scope."""
    if os.path.exists(APP_SOCK_PATH):
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
                s.settimeout(0.45)
                s.connect(APP_SOCK_PATH)
                s.sendall(b"raise\n")
                if s.recv(64).decode("utf-8", errors="ignore").strip() == "ok":
                    return True
        except OSError:
            pass

    for desktop in (
        os.path.expanduser("~/.local/share/applications/v60-float-hub.desktop"),
        "/usr/share/applications/v60-float-hub.desktop",
    ):
        if os.path.exists(desktop) and shutil.which("kioclient"):
            run_bg(["kioclient", "exec", desktop])
            return True

    if shutil.which("systemd-run"):
        run_bg(["systemd-run", "--user", "--no-block", "--collect", "/usr/bin/python3", "/usr/local/bin/v60-float-hub.py"])
        return True

    run_bg(["/usr/local/bin/v60-float-hub.py"])
    return True


_SHORT_LABELS = {
    "xbox:A": "A", "xbox:B": "B", "xbox:X": "X", "xbox:Y": "Y",
    "xbox:LB": "LB", "xbox:RB": "RB", "xbox:LT": "LT", "xbox:RT": "RT",
    "xbox:START": "STR", "xbox:SELECT": "SEL", "xbox:L3": "L3", "xbox:R3": "R3",
    "xbox:MODE": "HUB", "xbox:lstick": "LS", "xbox:rstick": "RS", "xbox:dpad": "D",
    "mouse:mleft": "LMB", "mouse:mright": "RMB", "mouse:cam": "CAM",
    "kbd:wasd": "WASD", "kbd:arrows": "ARW",
    "key:space": "SPC", "key:shift": "SHF", "key:ctrl": "CTL", "key:esc": "ESC",
    "key:enter": "ENT", "key:tab": "TAB", "key:up": "↑", "key:down": "↓",
    "key:left": "←", "key:right": "→",
    "combo:alt+tab": "ATAB", "combo:alt+enter": "AENT", "combo:alt+f4": "AF4",
}

_XBOX_CANDIDATES = [
    ("A", "xbox:A", "button", 54, "#30D158"),
    ("B", "xbox:B", "button", 54, "#FF453A"),
    ("X", "xbox:X", "button", 54, "#0A84FF"),
    ("Y", "xbox:Y", "button", 54, "#FF9F0A"),
    ("LB", "xbox:LB", "button", 56, "#5AC8FA"),
    ("RB", "xbox:RB", "button", 56, "#5AC8FA"),
    ("LT", "xbox:LT", "button", 58, "#0A84FF"),
    ("RT", "xbox:RT", "button", 58, "#0A84FF"),
    ("L3", "xbox:L3", "button", 52, "#BF5AF2"),
    ("R3", "xbox:R3", "button", 52, "#BF5AF2"),
    ("STR", "xbox:START", "button", 48, "#8E8E93"),
    ("SEL", "xbox:SELECT", "button", 48, "#8E8E93"),
    ("LS", "xbox:lstick", "lstick", 110, "#5AC8FA"),
    ("RS", "xbox:rstick", "rstick", 110, "#5AC8FA"),
    ("D", "xbox:dpad", "dpad", 104, "#8E8E93"),
]

_KBD_CANDIDATES = [
    ("SPC", "key:space", "button", 60, "#0A84FF"),
    ("SHF", "key:shift", "button", 56, "#FF9F0A"),
    ("CTL", "key:ctrl", "button", 54, "#FF9F0A"),
    ("E", "key:e", "button", 54, "#30D158"),
    ("R", "key:r", "button", 54, "#5AC8FA"),
    ("F", "key:f", "button", 54, "#30D158"),
    ("ESC", "key:esc", "button", 54, "#FF453A"),
    ("TAB", "key:tab", "button", 54, "#8E8E93"),
    ("Q", "key:q", "button", 52, "#BF5AF2"),
    ("C", "key:c", "button", 52, "#BF5AF2"),
    ("1", "key:1", "button", 48, "#0A84FF"),
    ("2", "key:2", "button", 48, "#0A84FF"),
    ("3", "key:3", "button", 48, "#0A84FF"),
    ("4", "key:4", "button", 48, "#0A84FF"),
    ("LMB", "mouse:mleft", "button", 58, "#FFFFFF"),
    ("RMB", "mouse:mright", "button", 58, "#FFFFFF"),
    ("WASD", "kbd:wasd", "lstick", 110, "#5AC8FA"),
    ("CAM", "mouse:cam", "rstick", 110, "#BF5AF2"),
    ("ARW", "kbd:arrows", "dpad", 104, "#8E8E93"),
]


def short_label_for_bind(bind):
    if bind == "none" or not bind:
        return "?"
    if bind in _SHORT_LABELS:
        return _SHORT_LABELS[bind]
    if bind.startswith("key:"):
        return bind.split(":", 1)[1].upper()[:5]
    if bind.startswith("xbox:"):
        return bind.split(":", 1)[1].upper()[:5]
    return bind[:5].upper()


def short_bind_tag(bind):
    if bind == "none" or not bind:
        return "Sin asignar"
    return "Mando" if str(bind).startswith("xbox:") else "Tecla"


def format_action_name(bind, tr_fn=None):
    _tr = tr_fn or (lambda s, **kw: s.format(**kw) if kw else s)
    if bind == "none" or not bind:
        return _tr("Sin asignar")
    if bind in BINDING_LABELS:
        return _tr(BINDING_LABELS[bind])
    stick_dpad = dict(STICK_BINDINGS + DPAD_BINDINGS)
    if bind in stick_dpad:
        return _tr(stick_dpad[bind])
    if bind == "mouse:mmiddle":
        return _tr("Ratón: Clic Central")
    if bind == "key:backspace":
        return _tr("Tecla: Retroceso")
    if bind == "key:del":
        return _tr("Tecla: Suprimir")
    if bind == "key:alt":
        return _tr("Tecla: Alt")
    if bind.startswith("combo:"):
        parts = "+".join(p.capitalize() for p in bind.split(":", 1)[1].split("+"))
        return _tr("Atajo: {combo}", combo=parts)
    if bind.startswith("key:"):
        k = bind.split(":", 1)[1].upper()
        return _tr("Tecla: {k}", k=k)
    return str(bind)


def build_action_catalog():
    """Full searchable catalog of gamepad buttons, sticks, d-pads, keyboard keys, mouse clicks & combos."""
    items = []
    seen = set()

    def add(bind, kind, cat):
        if bind in seen:
            return
        seen.add(bind)
        items.append((bind, kind, cat, short_label_for_bind(bind)))

    # Xbox buttons
    for b, _lbl in BINDING_OPTIONS:
        if b.startswith("xbox:"):
            add(b, "button", "xbox")
    # Common keyboard actions & shortcuts first
    for b in (
        "key:space", "key:shift", "key:ctrl", "key:alt", "key:esc", "key:enter", "key:tab",
        "key:backspace", "key:del", "key:up", "key:down", "key:left", "key:right",
        "combo:alt+tab", "combo:alt+enter", "combo:alt+f4",
        "combo:ctrl+c", "combo:ctrl+v", "combo:ctrl+z",
    ):
        add(b, "button", "kbd")
    # Mouse clicks
    for b in ("mouse:mleft", "mouse:mright", "mouse:mmiddle"):
        add(b, "button", "mouse")
    # Sticks & D-Pads
    for b, _lbl in STICK_BINDINGS:
        add(b, "rstick" if b in ("xbox:rstick", "mouse:cam") else "lstick", "mouse" if b == "mouse:cam" else ("xbox" if b.startswith("xbox:") else "kbd"))
    for b, _lbl in DPAD_BINDINGS:
        add(b, "dpad", "xbox" if b.startswith("xbox:") else "kbd")
    # All letters A-Z, numbers 0-9, F1-F12
    for ch in "wasdqerfcvzxtyuiopghjklbnm":
        add(f"key:{ch}", "button", "kbd")
    for d in "1234567890":
        add(f"key:{d}", "button", "kbd")
    for fn in range(1, 13):
        add(f"key:f{fn}", "button", "kbd")
    return items


ACTION_CATALOG = build_action_catalog()


def search_actions(query="", category="all", kind_filter=None, tr_fn=None):
    q = (query or "").strip().lower()
    out = []
    for bind, kind, cat, short_lbl in ACTION_CATALOG:
        if category != "all" and cat != category:
            continue
        if kind_filter == "button" and kind != "button":
            continue
        if kind_filter == "stick" and kind not in ("lstick", "rstick"):
            continue
        if kind_filter == "dpad" and kind != "dpad":
            continue
        disp = format_action_name(bind, tr_fn)
        if not q or q in disp.lower() or q in short_lbl.lower() or q in bind.lower():
            out.append((bind, kind, cat, short_lbl, disp))
    return out


def new_blank_control(ctrls, kind="button", cfg=None):
    xp, yp = _free_slot_pos(ctrls or [], cfg)
    bind = "none" if kind == "button" else ("xbox:lstick" if kind in ("lstick", "rstick") else "xbox:dpad")
    lbl = "?" if kind == "button" else short_label_for_bind(bind)
    return normalize_control({
        "id": f"c_{int(time.time() * 1000) % 100000}_{len(ctrls or [])}",
        "kind": kind,
        "label": lbl,
        "bind": bind,
        "xp": xp,
        "yp": yp,
        "size": 56 if kind == "button" else 108,
        "opacity": 0.68,
        "color": "#5AC8FA",
    })


def _free_slot_pos(ctrls, cfg):
    slots = (
        (0.50, 0.50), (0.40, 0.50), (0.60, 0.50),
        (0.50, 0.40), (0.50, 0.60), (0.35, 0.40),
        (0.65, 0.40), (0.35, 0.60), (0.65, 0.60),
    )
    for sx, sy in slots:
        if not any(abs(c.get("xp", 0) - sx) < 0.05 and abs(c.get("yp", 0) - sy) < 0.05 for c in ctrls):
            return snap_position(sx, sy, cfg or DEFAULT_CFG, ctrls)
    return snap_position(0.50, 0.50, cfg or DEFAULT_CFG, ctrls)


def next_free_control(ctrls, category="xbox", cfg=None):
    pool = _KBD_CANDIDATES if category == "kbd" else _XBOX_CANDIDATES
    used = {c.get("bind") for c in (ctrls or [])}
    pick = next((item for item in pool if item[1] not in used), pool[0])
    lbl, bind, kind, sz, col = pick
    xp, yp = _free_slot_pos(ctrls or [], cfg)
    return normalize_control({
        "id": f"c_{int(time.time() * 1000) % 100000}_{len(ctrls or [])}",
        "kind": kind,
        "label": lbl,
        "bind": bind,
        "xp": xp,
        "yp": yp,
        "size": sz,
        "opacity": 0.68,
        "color": col,
    })


def cycle_control_binding(ctrl):
    kind = ctrl.get("kind", "button")
    if kind in ("lstick", "rstick"):
        pool = [b for b, _ in STICK_BINDINGS]
    elif kind == "dpad":
        pool = [b for b, _ in DPAD_BINDINGS]
    else:
        pool = [b for b, _ in BINDING_OPTIONS]
    cur = ctrl.get("bind", pool[0])
    nxt = pool[(pool.index(cur) + 1) % len(pool)] if cur in pool else pool[0]
    ctrl["bind"] = nxt
    ctrl["label"] = short_label_for_bind(nxt)
    return ctrl


def send_socket_cmd(cmd, timeout=0.6):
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


def is_hub_running():
    return send_socket_cmd("ping", timeout=0.35) == "pong"


def trigger_haptic(ms=10):
    try:
        headers = {}
        tok_path = os.path.join(
            os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}",
            "v60-nav-back.token",
        )
        try:
            with open(tok_path, "r", encoding="utf-8") as tf:
                tok = tf.read().strip()
            if tok:
                headers["X-V60-Token"] = tok
        except OSError:
            pass
        req = urllib.request.Request(f"http://127.0.0.1:18923/vibrate?ms={int(ms)}", headers=headers)
        urllib.request.urlopen(req, timeout=0.15)
    except Exception:
        pass


def get_perf_profile():
    for path in ("/var/lib/v60-perf-profile", "/run/v60-perf-profile"):
        try:
            with open(path, "r", encoding="utf-8") as f:
                val = f.read().strip()
            if val in ("powersave", "balanced", "performance"):
                return val
        except Exception:
            pass
    try:
        with open("/sys/devices/system/cpu/cpufreq/policy7/scaling_max_freq", "r", encoding="utf-8") as f:
            f7 = int(f.read().strip())
        if f7 >= 2700000:
            return "performance"
        if f7 <= 1600000:
            return "powersave"
        return "balanced"
    except Exception:
        return "balanced"


def set_perf_profile(prof):
    if prof not in ("powersave", "balanced", "performance"):
        return False
    res = subprocess.run(
        ["sudo", "-n", "/usr/local/bin/v60-perf", prof],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=2.0,
    )
    return res.returncode == 0


def set_dp_mode(mode):
    if mode not in ("1080p60", "2k60", "4k30", "720p60"):
        return False
    run_bg(["/usr/local/bin/v60-dp-mode", mode])
    return True


def is_dp_connected():
    try:
        with open("/sys/class/drm/card1-DP-1/status", "r", encoding="utf-8") as f:
            return f.read().strip() == "connected"
    except Exception:
        return False


def toggle_plasma_keyboard():
    run_bg([
        "sh", "-c",
        "st=$(qdbus6 org.kde.KWin /VirtualKeyboard org.freedesktop.DBus.Properties.Get org.kde.kwin.VirtualKeyboard active 2>/dev/null); "
        "if [ \"$st\" = \"true\" ]; then tgt=false; else tgt=true; fi; "
        "qdbus6 org.kde.KWin /VirtualKeyboard org.freedesktop.DBus.Properties.Set org.kde.kwin.VirtualKeyboard active \"$tgt\""
    ])


def _read_sys_str(path, default=""):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return default


def _read_sys_int(path, default=0):
    try:
        return int(_read_sys_str(path, str(default)))
    except Exception:
        return default


def read_live_telemetry(prev_cpu=None):
    """Fast sysfs/procfs telemetry snapshot without external subprocesses."""
    cpu_pct = 0
    new_cpu = prev_cpu
    try:
        with open("/proc/stat", "r", encoding="utf-8") as f:
            first = f.readline()
        if first.startswith("cpu "):
            parts = [int(x) for x in first.split()[1:8]]
            idle, total = parts[3], sum(parts)
            new_cpu = (idle, total)
            if prev_cpu is not None and total > prev_cpu[1]:
                cpu_pct = clamp(int((1.0 - (idle - prev_cpu[0]) / max(1, total - prev_cpu[1])) * 100), 0, 100)
    except Exception:
        pass

    cpu_mhz = _read_sys_int("/sys/devices/system/cpu/cpu7/cpufreq/scaling_cur_freq", 0) // 1000
    gpu_cur = _read_sys_int("/sys/class/devfreq/3d00000.gpu/cur_freq", 0) // 1000000
    gpu_max = max(1, _read_sys_int("/sys/class/devfreq/3d00000.gpu/max_freq", 587000000) // 1000000)
    gpu_pct = None
    gpubusy = _read_sys_str("/sys/class/kgsl/kgsl-3d0/gpubusy", "")
    if gpubusy:
        parts = gpubusy.split()
        if len(parts) == 2 and parts[0].isdigit() and parts[1].isdigit() and int(parts[1]) > 0:
            gpu_pct = clamp(int(round(int(parts[0]) * 100 / int(parts[1]))), 0, 100)
    if gpu_pct is None:
        gpu_busy_pct = _read_sys_str("/sys/class/devfreq/3d00000.gpu/device/gpu_busy_percent", "")
        if gpu_busy_pct.isdigit():
            gpu_pct = clamp(int(gpu_busy_pct), 0, 100)
    if gpu_pct is None:
        gpu_pct = clamp(int(round(gpu_cur * 100 / gpu_max)), 0, 100)

    ram_used_gb = ram_tot_gb = 0.0
    ram_pct = 0
    try:
        tot = avail = 0
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for ln in f:
                if ln.startswith("MemTotal:"):
                    tot = int(ln.split()[1])
                elif ln.startswith("MemAvailable:"):
                    avail = int(ln.split()[1])
        if tot > 0:
            ram_tot_gb = tot / (1024 * 1024)
            ram_used_gb = max(0.0, (tot - avail) / (1024 * 1024))
            ram_pct = clamp(int(round((tot - avail) * 100 / tot)), 0, 100)
    except Exception:
        pass

    bat_pct = _read_sys_int("/sys/class/power_supply/qcom-battery/capacity", 0)
    v_uv = _read_sys_int("/sys/class/power_supply/qcom-battery/voltage_now", 0)
    i_ua = _read_sys_int("/sys/class/power_supply/qcom-battery/current_now", 0)
    pwr_w = abs((v_uv / 1e6) * (i_ua / 1e6))
    bat_ma = i_ua / 1000.0
    bat_temp = _read_sys_int("/sys/class/power_supply/qcom-battery/temp", 300) / 10.0
    ce = _read_sys_str("/sys/class/power_supply/pm8150b-charger/charging_enabled", "1")
    on = _read_sys_str("/sys/class/power_supply/pm8150b-charger/online", "0")
    qi_on = _read_sys_str("/sys/class/power_supply/wireless/online", "0")
    st = _read_sys_str("/sys/class/power_supply/qcom-battery/status", "--")
    if ce == "0":
        bat_mode = "BYP"
    elif (st == "Charging" or on == "1" or qi_on == "1") and i_ua >= -50000:
        bat_mode = "QI" if (qi_on == "1" and on != "1") else "CHG"
    else:
        bat_mode = "BAT"

    cpu_temp = gpu_temp = 0
    for p in glob.glob("/sys/class/thermal/thermal_zone*/type"):
        t = _read_sys_str(p)
        if t in ("cpu7-top-thermal", "cluster1-thermal") and cpu_temp == 0:
            cpu_temp = _read_sys_int(p.replace("/type", "/temp"), 0) // 1000
        elif t == "gpu-top-thermal":
            gpu_temp = _read_sys_int(p.replace("/type", "/temp"), 0) // 1000

    return {
        "cpu_pct": cpu_pct,
        "cpu_mhz": cpu_mhz,
        "cpu_temp": cpu_temp,
        "gpu_pct": gpu_pct,
        "gpu_mhz": gpu_cur,
        "gpu_temp": gpu_temp,
        "ram_used_gb": ram_used_gb,
        "ram_tot_gb": ram_tot_gb,
        "ram_pct": ram_pct,
        "bat_pct": bat_pct,
        "pwr_w": pwr_w,
        "bat_ma": bat_ma,
        "bat_temp": bat_temp,
        "bat_mode": bat_mode,
        "compact": f"{bat_pct}% {pwr_w:.1f}W · {cpu_temp}°C",
        "full": f"CPU {cpu_pct}% · GPU {gpu_pct}% · {cpu_temp}°C · {bat_pct}% {pwr_w:.1f}W",
    }, new_cpu


def read_hud_stats(detail="compact", prev_cpu=None):
    snap, new_cpu = read_live_telemetry(prev_cpu)
    return (snap["full"] if detail == "full" else snap["compact"]), new_cpu
