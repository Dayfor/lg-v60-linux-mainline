#!/usr/bin/env python3
"""Touch-integrated virtual mouse daemon for LG V60 on Plasma Mobile 6."""

import errno
import fcntl
import glob
import math
import os
import re
import select
import signal
import socket
import stat
import struct
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

UI_SET_EVBIT = 0x40045564
UI_SET_KEYBIT = 0x40045565
UI_SET_RELBIT = 0x40045566
UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502
EVIOCGRAB = 0x40044590

EV_SYN = 0x00
EV_KEY = 0x01
EV_REL = 0x02
EV_ABS = 0x03

SYN_REPORT = 0x00
REL_X = 0x00
REL_Y = 0x01
REL_WHEEL = 0x08

ABS_MT_SLOT = 0x2F
ABS_MT_TRACKING_ID = 0x39
ABS_MT_POSITION_X = 0x35
ABS_MT_POSITION_Y = 0x36

BTN_LEFT = 0x110
BTN_RIGHT = 0x111
BTN_MIDDLE = 0x112
KEY_ESC = 1
KEY_LEFTCTRL = 29
KEY_LEFTSHIFT = 42
KEY_LEFTALT = 56
KEY_LEFT = 105
KEY_LEFTMETA = 125
KEY_ASSISTANT = 583
KEY_BACK = 158

QT_TO_LINUX_KEY = {
    0x01000000: 1,    # Esc
    0x01000001: 15,   # Tab
    0x01000003: 14,   # Backspace
    0x01000004: 28,   # Return
    0x01000005: 28,   # Enter
    0x01000006: 110,  # Insert
    0x01000007: 111,  # Delete
    0x01000008: 119,  # Pause
    0x01000009: 99,   # Print
    0x01000010: 102,  # Home
    0x01000011: 107,  # End
    0x01000012: 105,  # Left
    0x01000013: 103,  # Up
    0x01000014: 106,  # Right
    0x01000015: 108,  # Down
    0x01000016: 104,  # PageUp
    0x01000017: 109,  # PageDown
    0x01000030: 59,   # F1
    0x01000031: 60,   # F2
    0x01000032: 61,   # F3
    0x01000033: 62,   # F4
    0x01000034: 63,   # F5
    0x01000035: 64,   # F6
    0x01000036: 65,   # F7
    0x01000037: 66,   # F8
    0x01000038: 67,   # F9
    0x01000039: 68,   # F10
    0x0100003A: 87,   # F11
    0x0100003B: 88,   # F12
    0x20: 57,         # Space
    0x27: 40,         # Apostrophe
    0x2B: 78,         # Plus (KPPlus)
    0x2C: 51,         # Comma
    0x2D: 12,         # Minus
    0x2E: 52,         # Period
    0x2F: 53,         # Slash
    0x30: 11, 0x31: 2, 0x32: 3, 0x33: 4, 0x34: 5,
    0x35: 6, 0x36: 7, 0x37: 8, 0x38: 9, 0x39: 10,
    0x3B: 39,         # Semicolon
    0x3D: 13,         # Equal
    0x41: 30, 0x42: 48, 0x43: 46, 0x44: 32, 0x45: 18,
    0x46: 33, 0x47: 34, 0x48: 35, 0x49: 23, 0x4A: 36,
    0x4B: 37, 0x4C: 38, 0x4D: 50, 0x4E: 49, 0x4F: 24,
    0x50: 25, 0x51: 16, 0x52: 19, 0x53: 31, 0x54: 20,
    0x55: 22, 0x56: 47, 0x57: 17, 0x58: 45, 0x59: 21,
    0x5A: 44,
    0x5B: 26,         # BracketLeft
    0x5C: 43,         # Backslash
    0x5D: 27,         # BracketRight
    0x60: 41,         # QuoteLeft
    0xD1: 39,         # Ntilde
}

SOCK_PATH = "/run/v60-mouse.sock"
STATE_PATH = "/run/v60-mouse.state"
ACTIVATE_DELAY = 0.15
SENS = 0.85
MOVE_THRESHOLD = 26.0
DRAG_HOLD_TIME = 0.42
TAP_MAX_TIME = 0.30
SCROLL_FACTOR = 1.0
SCROLL_STEP = 18.0

USER_UID = 1000
USER_GID = 1000
USER_ENV = {
    **os.environ,
    "XDG_RUNTIME_DIR": "/run/user/1000",
    "WAYLAND_DISPLAY": "wayland-0",
    "DBUS_SESSION_BUS_ADDRESS": "unix:path=/run/user/1000/bus",
}

INPUT_EVENT_STRUCT = struct.Struct("llHHi")
INPUT_EVENT_SIZE = INPUT_EVENT_STRUCT.size


def _ioc_read(ev_type: int, size: int) -> int:
    return (2 << 30) | (size << 16) | (ord("E") << 8) | (0x20 + ev_type)


def _has_bit(buf: bytes, bit: int) -> bool:
    idx = bit // 8
    return idx < len(buf) and bool(buf[idx] & (1 << (bit % 8)))


def _sysfs_name(ev_path: str) -> str:
    base = os.path.basename(ev_path)
    try:
        with open(f"/sys/class/input/{base}/device/name", "r", encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def _event_sort_key(path: str) -> int:
    m = re.search(r"event(\d+)$", path)
    return int(m.group(1)) if m else 999999


def discover_devices():
    """Find touchscreen and key devices dynamically from /sys/class/input & evdev bits."""
    events = sorted(glob.glob("/dev/input/event*"), key=_event_sort_key)
    ts_path = None
    ts_name = ""

    # Pass 1: Match LG V60 touchscreen by sysfs name
    for path in events:
        name = _sysfs_name(path)
        low = name.lower()
        if "v60 touch mouse" in low:
            continue
        if "sw42902" in low or "touchscreen" in low:
            ts_path = path
            ts_name = name
            break

    # Pass 2: Fallback to EVIOCGBIT(EV_ABS) checking ABS_MT_POSITION_X
    if ts_path is None:
        evioc_abs = _ioc_read(EV_ABS, 16)
        for path in events:
            name = _sysfs_name(path)
            if "v60 touch mouse" in name.lower():
                continue
            try:
                fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
                try:
                    bits = fcntl.ioctl(fd, evioc_abs, bytes(16))
                    if _has_bit(bits, ABS_MT_POSITION_X):
                        ts_path = path
                        ts_name = name
                        break
                finally:
                    os.close(fd)
            except OSError:
                continue

    if ts_path is None:
        raise RuntimeError("Touchscreen input device not found")

    key_devices = []
    evioc_key = _ioc_read(EV_KEY, 96)
    for path in events:
        if path == ts_path:
            continue
        name = _sysfs_name(path)
        low = name.lower()
        if any(skip in low for skip in ("v60 touch mouse", "v60 nav keys", "haptics", "headset jack")):
            continue
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
            try:
                bits = fcntl.ioctl(fd, evioc_key, bytes(96))
                if "gpio-keys" in low or _has_bit(bits, KEY_ASSISTANT):
                    key_devices.append((fd, path, name))
                    continue
            except OSError:
                os.close(fd)
                continue
            os.close(fd)
        except OSError:
            continue

    # Fallback if no device matched KEY_ASSISTANT / gpio-keys specifically
    if not key_devices:
        for path in events:
            if path == ts_path:
                continue
            name = _sysfs_name(path)
            low = name.lower()
            if any(skip in low for skip in ("v60 touch mouse", "v60 nav keys", "haptics", "headset jack")):
                continue
            try:
                fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
                key_devices.append((fd, path, name))
            except OSError:
                continue

    return ts_path, ts_name, key_devices


class VirtualMouse:
    def __init__(self):
        self.fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
        try:
            fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_KEY)
            for key in (BTN_LEFT, BTN_RIGHT, BTN_MIDDLE):
                fcntl.ioctl(self.fd, UI_SET_KEYBIT, key)
            fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_REL)
            for rel in (REL_X, REL_Y, REL_WHEEL):
                fcntl.ioctl(self.fd, UI_SET_RELBIT, rel)
            uinput_setup = struct.pack(
                "80sHHHHI" + "i" * 256,
                b"V60 Touch Mouse",
                3, 1, 1, 1, 0,
                *([0] * 256),
            )
            os.write(self.fd, uinput_setup)
            fcntl.ioctl(self.fd, UI_DEV_CREATE)
            time.sleep(0.10)
        except Exception:
            os.close(self.fd)
            raise

    def emit(self, ev_type: int, code: int, value: int):
        now = time.time()
        pkt = INPUT_EVENT_STRUCT.pack(int(now), int((now % 1.0) * 1e6), ev_type, code, int(value))
        os.write(self.fd, pkt)

    def move(self, dx: int, dy: int):
        if dx:
            self.emit(EV_REL, REL_X, dx)
        if dy:
            self.emit(EV_REL, REL_Y, dy)
        if dx or dy:
            self.emit(EV_SYN, SYN_REPORT, 0)

    def scroll(self, steps: int):
        if steps:
            self.emit(EV_REL, REL_WHEEL, steps)
            self.emit(EV_SYN, SYN_REPORT, 0)

    def click(self, btn: int, down=None):
        if down is None:
            self.emit(EV_KEY, btn, 1)
            self.emit(EV_SYN, SYN_REPORT, 0)
            self.emit(EV_KEY, btn, 0)
            self.emit(EV_SYN, SYN_REPORT, 0)
        else:
            self.emit(EV_KEY, btn, 1 if down else 0)
            self.emit(EV_SYN, SYN_REPORT, 0)

    def close(self):
        try:
            fcntl.ioctl(self.fd, UI_DEV_DESTROY)
        except OSError:
            pass
        try:
            os.close(self.fd)
        except OSError:
            pass




class VirtualNavKeys:
    """Minimal uinput device exposing navigation and shortcut keys."""

    def __init__(self):
        self._lock = threading.Lock()
        self.fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
        try:
            fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_KEY)
            all_keys = {KEY_BACK, KEY_ESC, KEY_LEFTCTRL, KEY_LEFTSHIFT, KEY_LEFTALT, KEY_LEFTMETA}
            all_keys.update(QT_TO_LINUX_KEY.values())
            for key in all_keys:
                fcntl.ioctl(self.fd, UI_SET_KEYBIT, key)
            uinput_setup = struct.pack(
                "80sHHHHI" + "i" * 256,
                b"V60 Nav Keys",
                3, 1, 1, 1, 0,
                *([0] * 256),
            )
            os.write(self.fd, uinput_setup)
            fcntl.ioctl(self.fd, UI_DEV_CREATE)
            time.sleep(0.05)
        except Exception:
            os.close(self.fd)
            raise

    def emit(self, ev_type: int, code: int, value: int):
        now = time.time()
        pkt = INPUT_EVENT_STRUCT.pack(int(now), int((now % 1.0) * 1e6), ev_type, code, int(value))
        os.write(self.fd, pkt)

    def tap_key(self, code: int):
        self.emit(EV_KEY, code, 1)
        self.emit(EV_SYN, SYN_REPORT, 0)
        time.sleep(0.02)
        self.emit(EV_KEY, code, 0)
        self.emit(EV_SYN, SYN_REPORT, 0)

    def tap_back(self):
        self.tap_key(KEY_BACK)

    def tap_escape(self):
        self.tap_key(KEY_ESC)

    def tap_alt_left(self):
        with self._lock:
            self.emit(EV_KEY, KEY_LEFTALT, 1)
            self.emit(EV_KEY, KEY_LEFT, 1)
            self.emit(EV_SYN, SYN_REPORT, 0)
            time.sleep(0.02)
            self.emit(EV_KEY, KEY_LEFT, 0)
            self.emit(EV_KEY, KEY_LEFTALT, 0)
            self.emit(EV_SYN, SYN_REPORT, 0)

    def tap_combo(self, qt_key: int, qt_mods: int) -> bool:
        code = QT_TO_LINUX_KEY.get(qt_key)
        if code is None:
            return False
        mod_codes = []
        if qt_mods & 0x04000000:
            mod_codes.append(KEY_LEFTCTRL)
        if qt_mods & 0x08000000:
            mod_codes.append(KEY_LEFTALT)
        if qt_mods & 0x02000000:
            mod_codes.append(KEY_LEFTSHIFT)
        if qt_mods & 0x10000000:
            mod_codes.append(KEY_LEFTMETA)
        with self._lock:
            if mod_codes:
                for mc in mod_codes:
                    self.emit(EV_KEY, mc, 1)
                self.emit(EV_SYN, SYN_REPORT, 0)
                time.sleep(0.012)
            self.emit(EV_KEY, code, 1)
            self.emit(EV_SYN, SYN_REPORT, 0)
            time.sleep(0.025)
            self.emit(EV_KEY, code, 0)
            self.emit(EV_SYN, SYN_REPORT, 0)
            if mod_codes:
                time.sleep(0.012)
                for mc in reversed(mod_codes):
                    self.emit(EV_KEY, mc, 0)
                self.emit(EV_SYN, SYN_REPORT, 0)
        return True

    def close(self):
        try:
            fcntl.ioctl(self.fd, UI_DEV_DESTROY)
        except OSError:
            pass
        try:
            os.close(self.fd)
        except OSError:
            pass


def _run_as_user(cmd):
    kwargs = {
        "env": USER_ENV,
        "capture_output": True,
        "text": True,
        "timeout": 1.5,
    }
    if os.geteuid() == 0:
        kwargs["user"] = USER_UID
        kwargs["group"] = USER_GID
    return subprocess.run(cmd, **kwargs)


def write_state(active: bool):
    tmp = f"{STATE_PATH}.tmp"
    val = "1\n" if active else "0\n"
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(val)
        os.chmod(tmp, 0o644)
        os.replace(tmp, STATE_PATH)
    except OSError:
        pass


def drain_fd(fd: int):
    while True:
        try:
            data = os.read(fd, 4096)
            if not data:
                break
        except BlockingIOError:
            break
        except OSError:
            break


def rotate_delta(dx_hw: float, dy_hw: float, rotation: int):
    if rotation == 2:
        return dy_hw, -dx_hw
    if rotation == 4:
        return -dx_hw, -dy_hw
    if rotation == 8:
        return -dy_hw, dx_hw
    return dx_hw, dy_hw


def main():
    ts_path, ts_name, key_devices = discover_devices()
    print(f"Touchscreen: {ts_path} ({ts_name})", flush=True)
    for _, kpath, kname in key_devices:
        print(f"Key device:  {kpath} ({kname})", flush=True)

    ts_fd = os.open(ts_path, os.O_RDONLY | os.O_NONBLOCK)
    key_fds = [fd for fd, _, _ in key_devices]

    if os.path.exists(SOCK_PATH):
        try:
            os.unlink(SOCK_PATH)
        except OSError:
            pass
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(SOCK_PATH)
    os.chmod(SOCK_PATH, 0o666)
    srv.listen(8)
    srv.setblocking(False)

    active = False
    pending_activate_at = None
    mouse = None
    nav_keys = VirtualNavKeys()

    class KeyHandler(BaseHTTPRequestHandler):
        def do_GET(self):
            parsed = urlparse(self.path)
            if parsed.path != "/key":
                self.send_response(404)
                self.end_headers()
                return
            qs = parse_qs(parsed.query)
            try:
                k = int(qs.get("k", ["0"])[0])
                m = int(qs.get("m", ["0"])[0])
            except ValueError:
                self.send_response(400)
                self.end_headers()
                return
            ok = nav_keys.tap_combo(k, m)
            self.send_response(200 if ok else 404)
            self.send_header("Content-Length", "0")
            self.end_headers()

        def log_message(self, format, *args):
            pass

    ThreadingHTTPServer.allow_reuse_address = True
    http_srv = ThreadingHTTPServer(("127.0.0.1", 18765), KeyHandler)
    threading.Thread(target=http_srv.serve_forever, daemon=True).start()
    slots = {}
    cur_slot = 0
    start_t = 0.0
    move_dist = 0.0
    moved = False
    dragging = False
    two_finger = False
    three_finger = False
    max_fingers = 0
    scroll_acc = 0.0
    rem_x = 0.0
    rem_y = 0.0

    rotation = 1
    rot_lock = threading.Lock()
    last_rot_check = 0.0
    rot_inflight = False

    notify_lock = threading.Lock()
    notify_id = 0

    running = True
    usr_toggle = [False]

    def handle_usr1(*_):
        usr_toggle[0] = True

    def handle_stop(*_):
        nonlocal running
        running = False

    signal.signal(signal.SIGUSR1, handle_usr1)
    signal.signal(signal.SIGTERM, handle_stop)
    signal.signal(signal.SIGINT, handle_stop)

    def refresh_rotation_async():
        nonlocal rot_inflight, last_rot_check
        with rot_lock:
            if rot_inflight:
                return
            rot_inflight = True
            last_rot_check = time.monotonic()

        def worker():
            nonlocal rotation, rot_inflight
            try:
                res = _run_as_user(["kscreen-doctor", "-o"])
                if res.returncode == 0 and res.stdout:
                    clean = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", res.stdout)
                    m = re.search(r"Rotation:\s*([1248])", clean)
                    if m:
                        new_rot = int(m.group(1))
                        with rot_lock:
                            rotation = new_rot
            except Exception:
                pass
            finally:
                with rot_lock:
                    rot_inflight = False

        threading.Thread(target=worker, daemon=True).start()

    def send_notify_async(enabled: bool):
        title = "Modo Ratón activado" if enabled else "Modo Ratón desactivado"
        body = (
            "Toca para mover/clic, 2 dedos clic derecho/scroll, Asistente para salir"
            if enabled
            else "Pantalla táctil directa restaurada"
        )

        def worker():
            nonlocal notify_id
            with notify_lock:
                rep_id = notify_id
                try:
                    res = _run_as_user([
                        "gdbus", "call", "--session",
                        "--dest", "org.freedesktop.Notifications",
                        "--object-path", "/org/freedesktop/Notifications",
                        "--method", "org.freedesktop.Notifications.Notify",
                        "Modo Ratón", str(rep_id), "input-mouse",
                        title, body, "[]", "{}", "1500",
                    ])
                    if res.returncode == 0 and res.stdout:
                        m = re.search(r"uint32\s+(\d+)", res.stdout)
                        if m:
                            notify_id = int(m.group(1))
                except Exception:
                    pass

        threading.Thread(target=worker, daemon=True).start()

    def clear_touch_state():
        nonlocal cur_slot, start_t, move_dist, moved, dragging, two_finger, three_finger, max_fingers, scroll_acc, rem_x, rem_y
        slots.clear()
        cur_slot = 0
        start_t = 0.0
        move_dist = 0.0
        moved = False
        dragging = False
        two_finger = False
        three_finger = False
        max_fingers = 0
        scroll_acc = 0.0
        rem_x = 0.0
        rem_y = 0.0

    def activate_now():
        nonlocal active, pending_activate_at, mouse
        pending_activate_at = None
        if active:
            return
        try:
            fcntl.ioctl(ts_fd, EVIOCGRAB, 1)
        except OSError as exc:
            print(f"EVIOCGRAB(1) failed: {exc}", file=sys.stderr, flush=True)
            active = False
            write_state(False)
            return
        drain_fd(ts_fd)
        clear_touch_state()
        try:
            mouse = VirtualMouse()
        except Exception as exc:
            print(f"VirtualMouse create failed: {exc}", file=sys.stderr, flush=True)
            try:
                fcntl.ioctl(ts_fd, EVIOCGRAB, 0)
            except OSError:
                pass
            mouse = None
            active = False
            write_state(False)
            return
        active = True
        write_state(True)
        mouse.move(2, 0)
        mouse.move(-2, 0)
        refresh_rotation_async()
        send_notify_async(True)

    def deactivate_now(notify: bool = True):
        nonlocal active, pending_activate_at, mouse, dragging
        was_active = active
        pending_activate_at = None
        active = False
        if dragging and mouse is not None:
            try:
                mouse.click(BTN_LEFT, False)
            except OSError:
                pass
        clear_touch_state()
        if mouse is not None:
            mouse.close()
            mouse = None
        try:
            fcntl.ioctl(ts_fd, EVIOCGRAB, 0)
        except OSError:
            pass
        write_state(False)
        if notify and was_active:
            send_notify_async(False)

    def set_target_state(enable: bool, delay: bool):
        nonlocal pending_activate_at
        if enable:
            if active:
                pending_activate_at = None
                return True
            if delay:
                pending_activate_at = time.monotonic() + ACTIVATE_DELAY
                write_state(True)
                return True
            activate_now()
            return active
        else:
            was_pending = pending_activate_at is not None
            deactivate_now(notify=active)
            if was_pending:
                write_state(False)
            return False

    def logical_active() -> bool:
        return active or (pending_activate_at is not None)

    write_state(False)

    try:
        while running:
            now = time.monotonic()
            if pending_activate_at is not None and now >= pending_activate_at:
                activate_now()

            if active and (now - last_rot_check) >= 1.5:
                refresh_rotation_async()

            timeout = 0.05
            if pending_activate_at is not None:
                timeout = max(0.005, min(0.05, pending_activate_at - now))

            try:
                rlist, _, _ = select.select([srv, ts_fd] + key_fds, [], [], timeout)
            except InterruptedError:
                rlist = []

            now = time.monotonic()
            if usr_toggle[0]:
                usr_toggle[0] = False
                set_target_state(not logical_active(), delay=False)

            if active and mouse is not None and len(slots) == 1 and not moved and not dragging and not two_finger and not three_finger:
                if (now - start_t) > DRAG_HOLD_TIME:
                    dragging = True
                    mouse.click(BTN_LEFT, True)

            for fd in rlist:
                if fd is srv:
                    while True:
                        try:
                            conn, _ = srv.accept()
                        except BlockingIOError:
                            break
                        try:
                            conn.settimeout(0.2)
                            cmd = conn.recv(64).decode("utf-8", errors="ignore").strip().lower()
                            if cmd in ("", "toggle"):
                                state = set_target_state(not logical_active(), delay=True)
                            elif cmd == "toggle-now":
                                state = set_target_state(not logical_active(), delay=False)
                            elif cmd == "on":
                                state = set_target_state(True, delay=True)
                            elif cmd == "off":
                                state = set_target_state(False, delay=False)
                            elif cmd in ("back", "back-android"):
                                nav_keys.tap_back()
                                conn.sendall(b"ok\n")
                            elif cmd == "back-altleft":
                                nav_keys.tap_alt_left()
                                conn.sendall(b"ok\n")
                            elif cmd == "back-esc":
                                nav_keys.tap_escape()
                                conn.sendall(b"ok\n")
                            else:
                                if cmd == "status":
                                    state = logical_active()
                                else:
                                    state = logical_active()
                                conn.sendall(b"1\n" if state else b"0\n")
                        except OSError:
                            pass
                        finally:
                            conn.close()
                    continue

                while True:
                    try:
                        data = os.read(fd, INPUT_EVENT_SIZE * 32)
                    except BlockingIOError:
                        break
                    except OSError as exc:
                        if exc.errno in (errno.EAGAIN, errno.EINTR):
                            continue
                        break
                    if not data:
                        break

                    n_ev = len(data) // INPUT_EVENT_SIZE
                    for i in range(0, n_ev * INPUT_EVENT_SIZE, INPUT_EVENT_SIZE):
                        _, _, et, code, val = INPUT_EVENT_STRUCT.unpack_from(data, i)
                        if fd in key_fds:
                            if et == EV_KEY and code == KEY_ASSISTANT and val == 1:
                                set_target_state(not logical_active(), delay=False)
                        elif fd == ts_fd and active and mouse is not None and et == EV_ABS:
                            if code == ABS_MT_SLOT:
                                cur_slot = val
                            elif code == ABS_MT_TRACKING_ID:
                                if val == -1:
                                    slots.pop(cur_slot, None)
                                    if not slots:
                                        if dragging:
                                            mouse.click(BTN_LEFT, False)
                                            dragging = False
                                        elif max_fingers >= 3 and not moved:
                                            mouse.click(BTN_MIDDLE)
                                        elif max_fingers == 2 and not moved:
                                            mouse.click(BTN_RIGHT)
                                        elif max_fingers == 1 and not moved and (now - start_t) < TAP_MAX_TIME:
                                            mouse.click(BTN_LEFT)
                                        two_finger = False
                                        three_finger = False
                                        max_fingers = 0
                                else:
                                    slots[cur_slot] = [None, None, None, None]
                                    if len(slots) == 1:
                                        start_t = now
                                        move_dist = 0.0
                                        moved = False
                                        two_finger = False
                                        three_finger = False
                                        max_fingers = 1
                                        rem_x = 0.0
                                        rem_y = 0.0
                                        scroll_acc = 0.0
                                    elif len(slots) == 2 and not dragging:
                                        two_finger = True
                                        max_fingers = max(max_fingers, 2)
                                        move_dist = 0.0
                                        moved = False
                                        scroll_acc = 0.0
                                        for s in slots.values():
                                            s[2] = s[0]
                                            s[3] = s[1]
                                    elif len(slots) >= 3 and not dragging:
                                        three_finger = True
                                        max_fingers = max(max_fingers, len(slots))
                                        move_dist = 0.0
                                        moved = False
                                        for s in slots.values():
                                            s[2] = s[0]
                                            s[3] = s[1]
                            elif code == ABS_MT_POSITION_X and cur_slot in slots:
                                slot = slots[cur_slot]
                                ox = slot[0]
                                slot[0] = val
                                if slot[2] is None:
                                    slot[2] = val
                                if ox is not None:
                                    dx_hw = float(val - ox)
                                    if slot[2] is not None and slot[3] is not None and slot[1] is not None:
                                        if math.hypot(val - slot[2], slot[1] - slot[3]) > MOVE_THRESHOLD:
                                            moved = True
                                    elif abs(val - slot[2]) > MOVE_THRESHOLD:
                                        moved = True
                                    with rot_lock:
                                        cur_rot = rotation
                                    dx, dy = rotate_delta(dx_hw * SENS, 0.0, cur_rot)
                                    if two_finger and not three_finger:
                                        if dy:
                                            scroll_acc += dy * SCROLL_FACTOR
                                            st = int(scroll_acc / SCROLL_STEP)
                                            if st:
                                                mouse.scroll(-st)
                                                scroll_acc -= st * SCROLL_STEP
                                    elif len(slots) == 1 and not two_finger and not three_finger and (moved or dragging):
                                        rem_x += dx
                                        rem_y += dy
                                        ix = int(rem_x)
                                        iy = int(rem_y)
                                        if ix or iy:
                                            mouse.move(ix, iy)
                                            rem_x -= ix
                                            rem_y -= iy
                            elif code == ABS_MT_POSITION_Y and cur_slot in slots:
                                slot = slots[cur_slot]
                                oy = slot[1]
                                slot[1] = val
                                if slot[3] is None:
                                    slot[3] = val
                                if oy is not None:
                                    dy_hw = float(val - oy)
                                    if slot[2] is not None and slot[3] is not None and slot[0] is not None:
                                        if math.hypot(slot[0] - slot[2], val - slot[3]) > MOVE_THRESHOLD:
                                            moved = True
                                    elif abs(val - slot[3]) > MOVE_THRESHOLD:
                                        moved = True
                                    with rot_lock:
                                        cur_rot = rotation
                                    dx, dy = rotate_delta(0.0, dy_hw * SENS, cur_rot)
                                    if two_finger and not three_finger:
                                        if dy:
                                            scroll_acc += dy * SCROLL_FACTOR
                                            st = int(scroll_acc / SCROLL_STEP)
                                            if st:
                                                mouse.scroll(-st)
                                                scroll_acc -= st * SCROLL_STEP
                                    elif len(slots) == 1 and not two_finger and not three_finger and (moved or dragging):
                                        rem_x += dx
                                        rem_y += dy
                                        ix = int(rem_x)
                                        iy = int(rem_y)
                                        if ix or iy:
                                            mouse.move(ix, iy)
                                            rem_x -= ix
                                            rem_y -= iy
    finally:
        deactivate_now(notify=False)
        try:
            http_srv.shutdown()
            http_srv.server_close()
        except Exception:
            pass
        nav_keys.close()
        try:
            srv.close()
        except OSError:
            pass
        for path in (SOCK_PATH, STATE_PATH):
            try:
                if os.path.exists(path):
                    os.unlink(path)
            except OSError:
                pass
        try:
            os.close(ts_fd)
        except OSError:
            pass
        for fd in key_fds:
            try:
                os.close(fd)
            except OSError:
                pass


if __name__ == "__main__":
    main()
