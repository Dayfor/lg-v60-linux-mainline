#!/usr/bin/env python3
"""Cámara Pro V60 / V60 Pro Camera — Interfaz pro GTK4 + libcamera + Venus HW.

Controles e instrumentación REALES del hardware del LG V60 ThinQ (timelm):
- 3 sensores físicos: S5KGW1 (1x 26mm + OIS), S5K3M5 (0.5x 12mm Ultra), S5K3J1 (Frontal 10MP)
- Zoom 2x (52mm) por recorte central real (videocrop) sobre S5KGW1
- Histograma RGB en tiempo real (muestreado de la vista previa vía GStreamer appsink + Cairo)
- Medidor VU estéreo real (GStreamer level sobre pulsesrc en modo Video / grabación)
- Retícula central de enfoque + cuadrícula 3×3
- Barra horizontal PRO MANUAL: AWB (Auto libcamera), FOCUS (VCM real), ISO (analogue_gain),
  SHUTTER (exposure), EV (compensación real sobre exposición) con escala de precisión
- Flash/Linterna (white:flash), selector de micrófono (Normal / ASMR Estéreo)
- Video Venus HW H.264 / HEVC (720p / 1080p / 4K) con videoflip 90l SOLO en vista previa
  (evita cuelgue de Venus con anchos no alineados a 16 como 1080×1920)
- Miniatura real de la última foto en el botón de galería
"""

import argparse
import datetime
import glob
import os
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time

from PIL import Image, ImageChops, ImageOps

from v60_i18n import detect_lang

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
gi.require_version("Gst", "1.0")
from gi.repository import Gdk, GLib, Gst, Gtk

Gst.init(None)

FLASH_DIR = "/sys/class/leds/white:flash"
PHOTO_DIR = os.path.expanduser("~/Pictures/V60-Camera")
VIDEO_DIR = os.path.expanduser("~/Videos/V60-Camera")
HIST_BINS = 48

VIDEO_RES_OPTS = [
    (1280, 720, "720p"),
    (1920, 1080, "1080p"),
    (3840, 2160, "4K"),
]
VIDEO_CODECS = [
    ("h264", "H.264", "v4l2h264enc ! h264parse"),
    ("h265", "HEVC", "v4l2h265enc ! h265parse"),
]

CAMERAS = [
    {
        "key": "main",
        "sensor": "s5kgw1",
        "chip_label": "S5KGW1 · 16MP",
        "aperture": "f/1.8",
        "vcm": "lc898217xc",
        "flash": True,
        "camera_id": "/base/soc@0/cci@ac4f000/i2c-bus@0/camera@3d",
        "node": "libcamera_input._base_soc_0_cci_ac4f000_i2c-bus_0_camera_3d",
        "label_es": "1x 64MP→16MP OIS",
        "label_en": "1x 64MP→16MP OIS",
        "modes": [
            (4616, 3468, "16MP 4:3"),
            (4616, 2600, "4K+ 16:9"),
            (3840, 2160, "4K 16:9"),
            (1920, 1080, "FHD 16:9"),
        ],
    },
    {
        "key": "ultrawide",
        "sensor": "s5k3m5",
        "chip_label": "S5K3M5 · 13MP",
        "aperture": "f/1.9",
        "vcm": None,
        "flash": False,
        "camera_id": "/base/soc@0/cci@ac4f000/i2c-bus@1/camera@10",
        "node": "libcamera_input._base_soc_0_cci_ac4f000_i2c-bus_1_camera_10",
        "label_es": "0.5x Ultra 13MP",
        "label_en": "0.5x Ultra 13MP",
        "modes": [
            (4200, 3120, "13MP 4:3"),
            (3840, 2160, "4K 16:9"),
            (2096, 1184, "HD 16:9"),
        ],
    },
    {
        "key": "front",
        "sensor": "s5k3j1",
        "chip_label": "S5K3J1 · 10MP",
        "aperture": "f/1.9",
        "vcm": "dw9807",
        "flash": False,
        "camera_id": "/base/soc@0/cci@ac50000/i2c-bus@0/camera@2d",
        "node": "libcamera_input._base_soc_0_cci_ac50000_i2c-bus_0_camera_2d",
        "label_es": "Frontal 10MP",
        "label_en": "Front 10MP",
        "modes": [
            (3640, 2736, "10MP 4:3"),
            (3640, 2052, "FHD+ 16:9"),
            (1920, 1080, "FHD 16:9"),
        ],
    },
]

STRINGS = {
    "es": {
        "title": "Cámara Pro V60",
        "night": "NOCHE",
        "video": "VIDEO",
        "photo": "FOTO",
        "pro": "PRO MANUAL",
        "flash_off": "Flash: No",
        "flash_torch": "Linterna",
        "flash_auto": "Flash: Sí",
        "mic_std": "Mic: Normal",
        "mic_asmr": "Mic: ASMR",
        "ready": "Listo",
        "capturing": "Capturando...",
        "capturing_hdr": "HDR (3 exposiciones)...",
        "capturing_night": "Noche (apilando 3 frames)...",
        "saved_photo": "Guardada: {name}",
        "saved_hdr": "HDR guardado: {name}",
        "saved_night": "Noche guardada: {name}",
        "saved_video": "Video guardado: {name}",
        "recording": "REC {t}",
        "err_preview": "Error de vista previa",
        "err_capture": "Error: {err}",
        "auto": "Auto",
    },
    "en": {
        "title": "V60 Pro Camera",
        "night": "NIGHT",
        "video": "VIDEO",
        "photo": "PHOTO",
        "pro": "PRO MANUAL",
        "flash_off": "Flash: Off",
        "flash_torch": "Torch",
        "flash_auto": "Flash: On",
        "mic_std": "Mic: Normal",
        "mic_asmr": "Mic: ASMR",
        "ready": "Ready",
        "capturing": "Capturing...",
        "capturing_hdr": "HDR (3 exposures)...",
        "capturing_night": "Night (stacking 3 frames)...",
        "saved_photo": "Saved: {name}",
        "saved_hdr": "HDR saved: {name}",
        "saved_night": "Night saved: {name}",
        "saved_video": "Saved video: {name}",
        "recording": "REC {t}",
        "err_preview": "Preview error",
        "err_capture": "Error: {err}",
        "auto": "Auto",
    },
}

ROTATIONS = [
    ("90r", "90°"),
    ("180", "180°"),
    ("90l", "270°"),
    ("identity", "0°"),
]


def t(key: str, **kwargs) -> str:
    lang = detect_lang()
    tbl = STRINGS["es"] if lang == "es" else STRINGS["en"]
    text = tbl.get(key, STRINGS["en"].get(key, key))
    return text.format(**kwargs) if kwargs else text


def discover_subdevs() -> dict:
    """Discover /dev/v4l-subdev* nodes by matching prefix against sensor/VCM names."""
    found = {}
    for sys_path in sorted(glob.glob("/sys/class/video4linux/v4l-subdev*")):
        name_file = os.path.join(sys_path, "name")
        try:
            with open(name_file, "r", encoding="utf-8") as fp:
                dev_name = fp.read().strip()
        except OSError:
            continue
        dev_node = os.path.join("/dev", os.path.basename(sys_path))
        prefix = dev_name.split()[0]
        if prefix not in found:
            found[prefix] = dev_node
    return found


def read_ctrl_bounds(subdev: str) -> dict:
    """Parse min/max/default for exposure, analogue_gain, focus_absolute from v4l2-ctl."""
    bounds = {
        "exposure": (4, 2756, 1000),
        "analogue_gain": (1, 16, 1),
        "focus_absolute": (0, 1023, 0),
    }
    if not subdev or not os.path.exists(subdev):
        return bounds
    try:
        out = subprocess.check_output(
            ["v4l2-ctl", "-d", subdev, "--list-ctrls"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=3,
        )
    except Exception:
        return bounds

    for line in out.splitlines():
        for key in ("exposure", "analogue_gain", "focus_absolute"):
            if re.search(rf"\b{key}\b", line):
                m_min = re.search(r"min=(-?\d+)", line)
                m_max = re.search(r"max=(-?\d+)", line)
                m_def = re.search(r"default=(-?\d+)", line)
                if m_min and m_max and m_def:
                    bounds[key] = (int(m_min.group(1)), int(m_max.group(1)), int(m_def.group(1)))
    return bounds


def set_v4l2_ctrl(subdev: str, ctrl: str, val: int) -> bool:
    if not subdev or not os.path.exists(subdev):
        return False
    res = subprocess.run(
        ["v4l2-ctl", "-d", subdev, f"--set-ctrl={ctrl}={int(val)}"],
        capture_output=True,
        text=True,
        timeout=3,
    )
    return res.returncode == 0


def set_flash_brightness(val: int) -> bool:
    b_path = os.path.join(FLASH_DIR, "brightness")
    m_path = os.path.join(FLASH_DIR, "max_brightness")
    if not os.path.exists(b_path):
        return False
    try:
        max_b = 255
        if os.path.exists(m_path):
            with open(m_path, "r", encoding="utf-8") as fp:
                max_b = int(fp.read().strip())
        clamped = max(0, min(int(val), max_b))
        with open(b_path, "w", encoding="utf-8") as fp:
            fp.write(str(clamped))
        return True
    except OSError:
        return False


def get_flash_brightness() -> int:
    b_path = os.path.join(FLASH_DIR, "brightness")
    try:
        with open(b_path, "r", encoding="utf-8") as fp:
            return int(fp.read().strip())
    except OSError:
        return -1


def switch_pipewire_mic(use_asmr: bool) -> bool:
    """Switch PipeWire card profile between Standard Mic and ASMR Stereo Mic2."""
    profile = (
        "HiFi (Headphones2, Mic2, Speaker)"
        if use_asmr
        else "HiFi (Headphones2, Mic, Speaker)"
    )
    res = subprocess.run(
        ["pactl", "set-card-profile", "alsa_card.platform-sound", profile],
        capture_output=True,
        text=True,
        timeout=3,
    )
    return res.returncode == 0


def fuse_hdr_images(paths: list, out_path: str) -> None:
    """Real 3-frame exposure-bracketed HDR blend using Pillow (shadows + mid + highlights)."""
    imgs = [Image.open(p).convert("RGB") for p in paths]
    if len(imgs) < 3:
        imgs[0].save(out_path, "JPEG", quality=93)
        return
    under, mid, over = imgs[0], imgs[1], imgs[2]
    # Luminance mask from mid frame: dark regions pull from overexposed, bright from underexposed
    luma = mid.convert("L")
    hi_mask = luma.point(lambda v: max(0, min(255, int((v - 135) * 2.2))))
    lo_mask = luma.point(lambda v: max(0, min(255, int((110 - v) * 2.2))))
    merged = Image.composite(over, mid, lo_mask)
    merged = Image.composite(under, merged, hi_mask)
    # Gentle local contrast polish
    merged = ImageOps.autocontrast(merged, cutoff=0.5)
    merged.save(out_path, "JPEG", quality=93)


def stack_night_images(paths: list, out_path: str) -> None:
    """Real multi-frame averaging stack to reduce sensor noise in low-light Night mode."""
    imgs = [Image.open(p).convert("RGB") for p in paths]
    acc = imgs[0]
    for i, im in enumerate(imgs[1:], start=2):
        acc = Image.blend(acc, im, 1.0 / i)
    acc = ImageOps.autocontrast(acc, cutoff=0.4)
    acc.save(out_path, "JPEG", quality=93)


def compute_rgb_histogram(rgb_bytes: bytes, bins: int = HIST_BINS):
    """Fast pure-Python RGB histogram from a tiny RGB frame."""
    r = [0] * bins
    g = [0] * bins
    b = [0] * bins
    scale = bins / 256.0
    n = len(rgb_bytes)
    step = 6  # sample every 2nd pixel for ultra-low CPU
    for i in range(0, n - 2, step):
        r[int(rgb_bytes[i] * scale)] += 1
        g[int(rgb_bytes[i + 1] * scale)] += 1
        b[int(rgb_bytes[i + 2] * scale)] += 1
    peak = max(max(r), max(g), max(b), 1)
    return (
        [v / peak for v in r],
        [v / peak for v in g],
        [v / peak for v in b],
    )


def crop_filter(width: int, height: int, zoom_2x: bool) -> str:
    if not zoom_2x:
        return ""
    cx = (width // 4) & ~1
    cy = (height // 4) & ~1
    return f"videocrop top={cy} bottom={cy} left={cx} right={cx} ! "


def capture_still_jpeg(
    camera_id: str,
    width: int,
    height: int,
    out_path: str,
    settle_frames: int = 8,
    video_dir: str = "90l",
    zoom_2x: bool = False,
) -> None:
    """Capture one settled JPEG frame at native sensor resolution via libcamerasrc."""
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    zc = crop_filter(width, height, zoom_2x)
    desc = (
        f'libcamerasrc camera-name="{camera_id}" ! '
        f"video/x-raw,width={width},height={height} ! "
        f"videoconvert ! {zc}videoflip video-direction={video_dir} ! "
        f"videoconvert ! jpegenc quality=92 ! "
        f"appsink name=sink emit-signals=false max-buffers=1 drop=true"
    )
    pipe = Gst.parse_launch(desc)
    sink = pipe.get_by_name("sink")
    if sink is None:
        pipe.set_state(Gst.State.NULL)
        raise RuntimeError("appsink unavailable")

    ret = pipe.set_state(Gst.State.PLAYING)
    if ret == Gst.StateChangeReturn.FAILURE:
        pipe.set_state(Gst.State.NULL)
        raise RuntimeError("pipeline failed to start")

    data = None
    bus = pipe.get_bus()
    try:
        for idx in range(settle_frames + 10):
            if bus is not None:
                err_msg = bus.pop_filtered(Gst.MessageType.ERROR)
                if err_msg is not None:
                    err, dbg = err_msg.parse_error()
                    raise RuntimeError(f"GStreamer error: {err.message} ({dbg})")
            sample = sink.emit("try-pull-sample", 3 * Gst.SECOND)
            if sample is None:
                if bus is not None:
                    err_msg = bus.pop_filtered(Gst.MessageType.ERROR)
                    if err_msg is not None:
                        err, dbg = err_msg.parse_error()
                        raise RuntimeError(f"GStreamer error: {err.message} ({dbg})")
                raise TimeoutError(f"timeout pulling frame {idx}")
            buf = sample.get_buffer()
            if idx >= settle_frames and buf is not None:
                ok, mapinfo = buf.map(Gst.MapFlags.READ)
                if ok:
                    data = bytes(mapinfo.data)
                    buf.unmap(mapinfo)
                    if len(data) > 2 and data[0:2] == b"\xff\xd8":
                        break
        if not data:
            raise RuntimeError("no valid JPEG frame pulled")
        with open(out_path, "wb") as fp:
            fp.write(data)
    finally:
        pipe.set_state(Gst.State.NULL)


def build_video_record_pipeline(
    camera_id: str,
    out_path: str,
    headless: bool = False,
    video_dir: str = "90l",
    width: int = 1280,
    height: int = 720,
    fps: int = 30,
    codec: str = "h264",
    with_meter: bool = False,
    mirror: bool = False,
):
    """Build Venus HW video recording pipeline.

    IMPORTANT: videoflip is placed ONLY on the preview branch so Venus always receives
    16-aligned landscape widths (1280, 1920, 3840). Passing 1080x1920 hangs/reboots Venus.
    """
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    if headless:
        preview_branch = "fakesink sync=false"
    else:
        preview_branch = "videoconvert ! gtk4paintablesink name=sink"
    mirror_el = "videoflip video-direction=horiz ! " if mirror else ""
    enc_chain = "v4l2h265enc ! h265parse" if codec == "h265" else "v4l2h264enc ! h264parse"
    lvl = "level name=audlvl post-messages=true interval=66000000 ! " if with_meter else ""
    tag_el = 'taginject tags="image-orientation=rotate-270" ! '
    desc = (
        f'libcamerasrc camera-name="{camera_id}" ! '
        f"video/x-raw,width={width},height={height} ! tee name=t "
        f"t. ! queue leaky=downstream max-size-buffers=2 ! "
        f"videoscale ! video/x-raw,width=1280,height=720 ! "
        f"videoconvert ! videoflip video-direction={video_dir} ! {mirror_el}{preview_branch} "
        f"t. ! queue max-size-buffers=8 ! videoconvert ! videorate ! "
        f"video/x-raw,format=NV12,framerate={fps}/1 ! "
        f"{enc_chain} ! queue ! {tag_el}mux. "
        f"pulsesrc ! audioconvert ! audioresample ! {lvl}avenc_aac ! queue ! mux. "
        f'mp4mux name=mux ! filesink location="{out_path}"'
    )
    return Gst.parse_launch(desc)


def stop_recording_pipeline(pipe) -> None:
    if pipe is None:
        return
    try:
        pipe.send_event(Gst.Event.new_eos())
        bus = pipe.get_bus()
        if bus is not None:
            bus.timed_pop_filtered(4 * Gst.SECOND, Gst.MessageType.EOS | Gst.MessageType.ERROR)
    finally:
        pipe.set_state(Gst.State.NULL)


def find_latest_photo() -> str:
    if not os.path.isdir(PHOTO_DIR):
        return ""
    files = glob.glob(os.path.join(PHOTO_DIR, "*.jpg"))
    if not files:
        return ""
    files.sort(key=lambda p: os.path.getmtime(p))
    return files[-1]


def fmt_exposure_shutter(val: int) -> str:
    """Format sensor exposure line count into an approximate shutter speed label."""
    if val <= 0:
        return "Auto"
    denom = max(1, int(round(30000.0 / max(val, 1))))
    if denom >= 1000:
        return f"1/{denom}s"
    if denom >= 10:
        return f"1/{denom}s"
    return f"{val/30000.0:.2f}s"


class V60CameraApp(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.lgv60.ProCamera")
        self.subdevs = discover_subdevs()
        self.cam_idx = 0
        self.zoom_2x = False
        self.mode_idx = 0
        self.flash_mode = 0  # 0=off, 1=torch, 2=flash-on-capture
        self.rot_idx = 2     # fixed 90l (270°) upright portrait
        self.vres_idx = 1    # default 1080p Venus HW encode
        self.vfps_opts = [30, 60]
        self.vfps_idx = 1    # default 60 fps (verified live via s5kgw1 M[8]!)
        self.codec_idx = 0   # default H.264
        self.asmr_mic = False
        self.recording = False
        self.rec_start = 0.0
        self.rec_path = ""
        self.rec_timer_id = None
        self.preview_pipe = None
        self.record_pipe = None
        self.meter_pipe = None
        self.capture_mode = "photo"
        self.last_rear_idx = 0
        self._busy = False
        self._suppress_ctrl = False
        self._toast_timer_id = None

        # Overlay & capture feature toggles (calm stock-LG defaults)
        self.grid_visible = False
        self.hist_visible = False
        self.hist_rgb_mode = False  # clean Luma histogram like LG Manual (tap to toggle RGB)
        self.reticle_visible = False
        self.hdr_enabled = False
        self.aspect_16_9 = False
        self.settings_visible = False
        self.timer_opts = [0, 3, 10]
        self.timer_idx = 0
        self.countdown_left = 0
        self._countdown_id = None
        self._tap_focus_xy = None   # (x, y) while tap-to-focus box is visible
        self._tap_focus_timer = None

        # Live telemetry state
        self._hist_data = ([0.0] * HIST_BINS, [0.0] * HIST_BINS, [0.0] * HIST_BINS)
        self._hist_last_ts = 0.0
        self._vu_levels = [-60.0, -60.0]

        # Pro manual state
        self.active_pro_param = "focus"
        self.ctrl_bounds = {
            "exposure": (4, 2756, 1000),
            "analogue_gain": (1, 16, 1),
            "focus_absolute": (0, 1023, 0),
        }
        self.pro_focus = 0
        self.pro_iso = 1
        self.pro_exp = 1000
        self.pro_ev = 0.0

        # Widgets
        self.win = None
        self.picture = None
        self.grid_area = None
        self.hist_area = None
        self.reticle_area = None
        self.vu_area = None
        self.rec_badge = None
        self.lens_pill = None
        self.sensor_lbl = None
        self.res_chip_btn = None
        self.hdr_btn = None
        self.aspect_btn = None
        self.timer_btn = None
        self.countdown_lbl = None
        self.aperture_lbl = None
        self.vu_overlay = None
        self.settings_box = None
        self.status_lbl = None
        self.lens_btns = {}
        self.mode_tab_btns = {}
        self.pro_strip = None
        self.pro_tile_btns = {}
        self.pro_val_lbls = {}
        self.pro_scale = None
        self.pro_scale_lbl = None
        self.flash_btn = None
        self.vres_btn = None
        self.codec_btn = None
        self.mic_btn = None
        self.shutter_btn = None
        self.flip_btn = None
        self.gallery_btn = None
        self.gallery_pic = None

    def current_cam(self):
        return CAMERAS[self.cam_idx]

    def current_mode(self):
        modes = self.current_cam()["modes"]
        return modes[min(self.mode_idx, len(modes) - 1)]

    def do_activate(self):
        if self.win is not None:
            self.win.present()
            return

        self._apply_css()
        self.win = Gtk.ApplicationWindow(application=self, title=t("title"))
        self.win.set_default_size(390, 820)
        self.win.connect("close-request", self._on_close)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.win.set_child(root)

        # Lock portrait rotation while camera app is active (restore on close)
        self._prev_rotation = None
        self._rot_stop = threading.Event()
        self._rot_thread = None
        self._lock_portrait_rotation()

        # 1. LG V60 stock pure-black top bar: Gear | (16:9)/(4:3) oval | HDR | Flash | Timer
        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        top_bar.add_css_class("cam-topbar")
        top_bar.set_homogeneous(True)

        gear_btn = Gtk.ToggleButton(label="⚙")
        gear_btn.add_css_class("lg-top-icon")
        gear_btn.connect("toggled", self._on_settings_toggled)
        top_bar.append(gear_btn)

        self.aspect_btn = Gtk.Button(label="4:3")
        self.aspect_btn.add_css_class("lg-oval-pill")
        self.aspect_btn.set_halign(Gtk.Align.CENTER)
        self.aspect_btn.set_valign(Gtk.Align.CENTER)
        self.aspect_btn.connect("clicked", self._on_aspect_toggle)
        top_bar.append(self.aspect_btn)

        self.hdr_btn = Gtk.ToggleButton(label="HDR")
        self.hdr_btn.add_css_class("lg-oval-toggle")
        self.hdr_btn.set_halign(Gtk.Align.CENTER)
        self.hdr_btn.set_valign(Gtk.Align.CENTER)
        self.hdr_btn.connect("toggled", self._on_hdr_toggled)
        top_bar.append(self.hdr_btn)

        self.flash_btn = Gtk.Button(label="⚡")
        self.flash_btn.add_css_class("lg-top-icon")
        self.flash_btn.set_tooltip_text(t("flash_off"))
        self.flash_btn.connect("clicked", self._on_flash_cycle)
        top_bar.append(self.flash_btn)

        self.timer_btn = Gtk.Button(label="⏱")
        self.timer_btn.add_css_class("lg-top-icon")
        self.timer_btn.connect("clicked", self._on_timer_cycle)
        top_bar.append(self.timer_btn)
        root.append(top_bar)

        # Hidden alias labels kept updated cleanly
        self.sensor_lbl = Gtk.Label(label=self.current_cam()["chip_label"])
        self.res_chip_btn = Gtk.Button(label=self.current_mode()[2])
        self.res_chip_btn.add_css_class("chip-btn")
        self.res_chip_btn.connect("clicked", self._on_res_chip_clicked)

        # Collapsible Settings drawer (floats as overlay at top of viewfinder so it never squishes)
        self.settings_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.settings_box.add_css_class("settings-drawer")
        self.settings_box.set_valign(Gtk.Align.START)
        self.settings_box.set_halign(Gtk.Align.FILL)
        self.settings_box.set_visible(False)

        srow1 = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        srow1.set_homogeneous(False)
        self.res_chip_btn.set_hexpand(True)
        srow1.append(self.res_chip_btn)

        grid_btn = Gtk.ToggleButton(label="3×3")
        grid_btn.add_css_class("chip-btn")
        grid_btn.set_hexpand(True)
        grid_btn.set_active(self.grid_visible)
        grid_btn.connect("toggled", self._on_grid_toggled)
        srow1.append(grid_btn)

        hist_btn = Gtk.ToggleButton(label="Hist")
        hist_btn.add_css_class("chip-btn")
        hist_btn.set_hexpand(True)
        hist_btn.set_active(self.hist_visible)
        hist_btn.connect("toggled", self._on_hist_toggled)
        srow1.append(hist_btn)

        ret_btn = Gtk.ToggleButton(label="Retíc.")
        ret_btn.add_css_class("chip-btn")
        ret_btn.set_hexpand(True)
        ret_btn.set_active(self.reticle_visible)
        ret_btn.connect("toggled", self._on_reticle_toggled)
        srow1.append(ret_btn)
        self.settings_box.append(srow1)

        srow2 = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        srow2.set_homogeneous(False)
        self.vres_btn = Gtk.Button(label=VIDEO_RES_OPTS[self.vres_idx][2])
        self.vres_btn.add_css_class("chip-btn")
        self.vres_btn.set_hexpand(True)
        self.vres_btn.connect("clicked", self._on_vres_cycle)
        srow2.append(self.vres_btn)

        self.codec_btn = Gtk.Button(label=VIDEO_CODECS[self.codec_idx][1])
        self.codec_btn.add_css_class("chip-btn")
        self.codec_btn.set_hexpand(True)
        self.codec_btn.connect("clicked", self._on_codec_cycle)
        srow2.append(self.codec_btn)

        self.vfps_btn = Gtk.Button(label=f"{self.vfps_opts[self.vfps_idx]} fps")
        self.vfps_btn.add_css_class("chip-btn")
        self.vfps_btn.set_hexpand(True)
        self.vfps_btn.connect("clicked", self._on_vfps_cycle)
        srow2.append(self.vfps_btn)

        self.mic_btn = Gtk.Button(label=t("mic_std"))
        self.mic_btn.add_css_class("chip-btn")
        self.mic_btn.set_hexpand(True)
        self.mic_btn.connect("clicked", self._on_mic_toggle)
        srow2.append(self.mic_btn)
        self.settings_box.append(srow2)

        # 2. Full-bleed edge-to-edge viewfinder with real-time Cairo HUD overlays
        vf_overlay = Gtk.Overlay()
        vf_overlay.set_vexpand(True)
        vf_overlay.set_hexpand(True)

        self.picture = Gtk.Picture()
        self.picture.set_content_fit(Gtk.ContentFit.COVER)
        self.picture.set_vexpand(True)
        self.picture.set_hexpand(True)
        self.picture.add_css_class("viewfinder")
        vf_overlay.set_child(self.picture)

        # 3x3 Rule-of-thirds grid
        self.grid_area = Gtk.DrawingArea()
        self.grid_area.set_can_target(False)
        self.grid_area.set_visible(self.grid_visible)
        self.grid_area.set_draw_func(self._draw_grid, None)
        vf_overlay.add_overlay(self.grid_area)

        # Center focus reticle (cyan ring + crosshair)
        self.reticle_area = Gtk.DrawingArea()
        self.reticle_area.set_can_target(False)
        self.reticle_area.set_visible(self.reticle_visible)
        self.reticle_area.set_draw_func(self._draw_reticle, None)
        vf_overlay.add_overlay(self.reticle_area)

        # Real-time RGB/Luma Histogram (top-left translucent card — tap to switch RGB/Luma)
        self.hist_area = Gtk.DrawingArea()
        self.hist_area.set_content_width(102)
        self.hist_area.set_content_height(48)
        self.hist_area.set_halign(Gtk.Align.START)
        self.hist_area.set_valign(Gtk.Align.START)
        self.hist_area.set_margin_start(10)
        self.hist_area.set_margin_top(10)
        self.hist_area.set_visible(self.hist_visible)
        self.hist_area.set_draw_func(self._draw_histogram, None)
        hist_click = Gtk.GestureClick()
        hist_click.connect("pressed", self._on_hist_clicked)
        self.hist_area.add_controller(hist_click)
        vf_overlay.add_overlay(self.hist_area)

        # Tap-to-focus gesture on viewfinder
        tap_click = Gtk.GestureClick()
        tap_click.connect("pressed", self._on_viewfinder_tap)
        self.picture.add_controller(tap_click)

        # Compact stereo VU meter overlay (shown ONLY in Video mode)
        self.vu_overlay = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        self.vu_overlay.add_css_class("vu-overlay")
        self.vu_overlay.set_halign(Gtk.Align.END)
        self.vu_overlay.set_valign(Gtk.Align.START)
        self.vu_overlay.set_margin_end(10)
        self.vu_overlay.set_margin_top(10)
        self.vu_overlay.set_visible(False)
        self.vu_overlay.set_can_target(False)
        self.vu_area = Gtk.DrawingArea()
        self.vu_area.set_content_width(110)
        self.vu_area.set_content_height(16)
        self.vu_area.set_draw_func(self._draw_vu, None)
        self.vu_overlay.append(self.vu_area)
        vf_overlay.add_overlay(self.vu_overlay)

        # Real aperture badge (shown ONLY in Manual Pro, like LG V30)
        self.aperture_lbl = Gtk.Label(label=f"{self.current_cam()['aperture']} · {self.current_cam()['chip_label']}")
        self.aperture_lbl.add_css_class("aperture-badge")
        self.aperture_lbl.set_halign(Gtk.Align.END)
        self.aperture_lbl.set_valign(Gtk.Align.START)
        self.aperture_lbl.set_margin_end(10)
        self.aperture_lbl.set_margin_top(10)
        self.aperture_lbl.set_visible(False)
        self.aperture_lbl.set_can_target(False)
        vf_overlay.add_overlay(self.aperture_lbl)

        # Self-timer big countdown overlay
        self.countdown_lbl = Gtk.Label(label="")
        self.countdown_lbl.add_css_class("countdown-lbl")
        self.countdown_lbl.set_halign(Gtk.Align.CENTER)
        self.countdown_lbl.set_valign(Gtk.Align.CENTER)
        self.countdown_lbl.set_visible(False)
        self.countdown_lbl.set_can_target(False)
        vf_overlay.add_overlay(self.countdown_lbl)

        # Live REC badge
        self.rec_badge = Gtk.Label(label="")
        self.rec_badge.add_css_class("rec-badge")
        self.rec_badge.set_halign(Gtk.Align.CENTER)
        self.rec_badge.set_valign(Gtk.Align.START)
        self.rec_badge.set_margin_top(12)
        self.rec_badge.set_visible(False)
        self.rec_badge.set_can_target(False)
        vf_overlay.add_overlay(self.rec_badge)

        # Toast status pill
        self.status_lbl = Gtk.Label(label=t("ready"))
        self.status_lbl.add_css_class("status-toast")
        self.status_lbl.set_halign(Gtk.Align.CENTER)
        self.status_lbl.set_valign(Gtk.Align.START)
        self.status_lbl.set_margin_top(12)
        self.status_lbl.set_visible(False)
        self.status_lbl.set_can_target(False)
        vf_overlay.add_overlay(self.status_lbl)
        # Settings drawer added AFTER HUD overlays so it is never obscured (CAM-19)
        vf_overlay.add_overlay(self.settings_box)

        # Signature LG V60 translucent bottom dock overlaid right on the viewfinder
        bottom_dock = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        bottom_dock.add_css_class("lg-bottom-scrim")
        bottom_dock.set_valign(Gtk.Align.END)
        bottom_dock.set_halign(Gtk.Align.FILL)

        # Row 1: Grid | centered circular lens pill | Histogram (Gtk.CenterBox -> never overflows 408px!)
        lens_row = Gtk.CenterBox()
        lens_row.set_margin_start(16)
        lens_row.set_margin_end(16)
        lens_row.set_margin_top(6)

        q_grid = Gtk.ToggleButton(label="▦")
        q_grid.add_css_class("lg-circle-icon")
        q_grid.set_active(self.grid_visible)
        q_grid.connect("toggled", self._on_grid_toggled)
        lens_row.set_start_widget(q_grid)

        self.lens_pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=2)
        self.lens_pill.add_css_class("lens-pill")
        self.lens_pill.set_halign(Gtk.Align.CENTER)
        self.lens_pill.set_valign(Gtk.Align.CENTER)
        for key, top_txt in (
            ("0.5x", "0.5x"),
            ("1x", "x1.0"),
            ("2x", "2x"),
        ):
            btn = Gtk.ToggleButton(label=top_txt)
            btn.add_css_class("lens-btn")
            btn.set_active(key == "1x")
            btn.connect("clicked", lambda b, k=key: self._on_lens_selected(k, b))
            self.lens_pill.append(btn)
            self.lens_btns[key] = btn
        lens_row.set_center_widget(self.lens_pill)

        q_hist = Gtk.ToggleButton(label="◔")
        q_hist.add_css_class("lg-circle-icon")
        q_hist.set_active(self.hist_visible)
        q_hist.connect("toggled", self._on_hist_toggled)
        lens_row.set_end_widget(q_hist)
        bottom_dock.append(lens_row)

        # Collapsible PRO MANUAL strip sits cleanly inside dock above modes
        self.pro_strip = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.pro_strip.add_css_class("pro-strip")
        self.pro_strip.set_visible(False)

        tiles_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=2)
        tiles_row.set_homogeneous(True)
        tile_defs = [
            ("wb", "WB", "AWB"),
            ("focus", "FOCUS", "AF"),
            ("iso", "ISO", "1"),
            ("shutter", "SHUTTER", "1/30s"),
            ("ev", "EV", "0.0"),
        ]
        for pk, hdr, init_val in tile_defs:
            tb = Gtk.Button()
            tb.add_css_class("pro-tile")
            if pk == self.active_pro_param:
                tb.add_css_class("pro-tile-active")
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
            hl = Gtk.Label(label=hdr)
            hl.add_css_class("pro-tile-hdr")
            vl = Gtk.Label(label=init_val)
            vl.add_css_class("pro-tile-val")
            box.append(hl)
            box.append(vl)
            tb.set_child(box)
            tb.connect("clicked", lambda _b, k=pk: self._select_pro_param(k))
            tiles_row.append(tb)
            self.pro_tile_btns[pk] = tb
            self.pro_val_lbls[pk] = vl
        self.pro_strip.append(tiles_row)

        ctrl_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        ctrl_row.set_margin_start(10)
        ctrl_row.set_margin_end(10)
        ctrl_row.set_margin_bottom(4)
        self.pro_scale_lbl = Gtk.Label(label="FOCUS")
        self.pro_scale_lbl.add_css_class("pro-scale-lbl")
        self.pro_scale_lbl.set_size_request(56, -1)
        ctrl_row.append(self.pro_scale_lbl)

        self.pro_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 1023, 1)
        self.pro_scale.set_hexpand(True)
        self.pro_scale.set_draw_value(False)
        self.pro_scale.add_css_class("pro-scale")
        self.pro_scale.connect("value-changed", self._on_pro_scale_changed)
        ctrl_row.append(self.pro_scale)

        rst_btn = Gtk.Button(label="AUTO")
        rst_btn.add_css_class("pro-auto-btn")
        rst_btn.connect("clicked", self._on_pro_reset)
        ctrl_row.append(rst_btn)
        self.pro_strip.append(ctrl_row)
        bottom_dock.append(self.pro_strip)

        # Row 2: Signature LG V60 mode row (active mode inside solid WHITE pill!)
        mode_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        mode_row.add_css_class("mode-row")
        mode_row.set_halign(Gtk.Align.CENTER)
        for mk, mlbl in (
            ("night", "Noche"),
            ("video", "Video"),
            ("photo", "Foto"),
            ("pro", "Manual"),
        ):
            mb = Gtk.Button(label=mlbl)
            mb.add_css_class("mode-tab")
            if mk == self.capture_mode:
                mb.add_css_class("mode-tab-active")
            mb.connect("clicked", lambda _b, k=mk: self._set_capture_mode(k))
            mode_row.append(mb)
            self.mode_tab_btns[mk] = mb
        bottom_dock.append(mode_row)

        # Row 3: Circular gallery thumb | LG translucent shutter ring | Circular flip button
        shutter_row = Gtk.CenterBox()
        shutter_row.add_css_class("shutter-bar")
        shutter_row.set_margin_start(28)
        shutter_row.set_margin_end(28)

        self.gallery_btn = Gtk.Button()
        self.gallery_btn.add_css_class("gallery-btn")
        self.gallery_btn.set_size_request(48, 48)
        self.gallery_btn.set_halign(Gtk.Align.CENTER)
        self.gallery_btn.set_valign(Gtk.Align.CENTER)
        self.gallery_pic = Gtk.Picture()
        self.gallery_pic.set_content_fit(Gtk.ContentFit.COVER)
        self.gallery_pic.set_size_request(42, 42)
        self.gallery_btn.set_child(self.gallery_pic)
        self.gallery_btn.connect("clicked", self._on_open_gallery)
        shutter_row.set_start_widget(self.gallery_btn)

        self.shutter_btn = Gtk.Button(label="")
        self.shutter_btn.add_css_class("shutter-circle")
        self.shutter_btn.set_size_request(74, 74)
        self.shutter_btn.set_halign(Gtk.Align.CENTER)
        self.shutter_btn.set_valign(Gtk.Align.CENTER)
        self.shutter_btn.connect("clicked", self._on_primary_shutter)
        shutter_row.set_center_widget(self.shutter_btn)

        self.flip_btn = Gtk.Button(label="↻")
        self.flip_btn.add_css_class("flip-btn")
        self.flip_btn.set_size_request(48, 48)
        self.flip_btn.set_halign(Gtk.Align.CENTER)
        self.flip_btn.set_valign(Gtk.Align.CENTER)
        self.flip_btn.connect("clicked", self._on_flip_camera)
        shutter_row.set_end_widget(self.flip_btn)

        bottom_dock.append(shutter_row)
        vf_overlay.add_overlay(bottom_dock)
        root.append(vf_overlay)

        self._refresh_gallery_thumb()
        self._sync_camera_controls()
        self._select_pro_param("focus")
        self.win.present()
        GLib.timeout_add(250, self._start_preview)

    def _apply_css(self):
        css = b"""
        window { background-color: #000000; color: #f5f5f5; }
        .cam-topbar { background-color: #000000; padding: 6px 6px; }
        .lg-top-icon { background: transparent; background-image: none; border: none; color: #f3f4f6; font-size: 16px; min-height: 36px; border-radius: 18px; }
        .lg-top-icon:checked { color: #fbbf24; }
        .lg-oval-pill { background: transparent; background-image: none; border: 1.5px solid rgba(255,255,255,0.75); color: #ffffff; border-radius: 9999px; padding: 1px 8px; min-height: 22px; font-size: 10px; font-weight: bold; }
        .lg-oval-toggle { background: transparent; background-image: none; border: 1.5px solid rgba(255,255,255,0.45); color: rgba(255,255,255,0.82); border-radius: 9999px; padding: 1px 8px; min-height: 22px; font-size: 10px; font-weight: bold; }
        .lg-oval-toggle:checked { background-color: #ffffff; color: #000000; border-color: #ffffff; }
        .lg-bottom-scrim { background-color: rgba(0,0,0,0.42); padding: 4px 0 8px 0; }
        .lg-circle-icon { background-color: rgba(0,0,0,0.38); background-image: none; border: 1px solid rgba(255,255,255,0.28); color: #ffffff; border-radius: 9999px; min-width: 34px; min-height: 34px; padding: 0; font-size: 14px; }
        .lg-circle-icon:checked { background-color: rgba(255,255,255,0.92); color: #000000; }
        .vu-overlay { background-color: rgba(0,0,0,0.58); border: 1px solid rgba(255,255,255,0.16); border-radius: 8px; padding: 4px 6px; }
        .aperture-badge { background-color: rgba(0,0,0,0.58); color: #f9fafb; border: 1px solid rgba(255,255,255,0.18); border-radius: 8px; padding: 3px 8px; font-size: 10px; font-weight: bold; }
        .countdown-lbl { color: #ffffff; font-size: 72px; font-weight: bold; text-shadow: 0 2px 12px rgba(0,0,0,0.85); }
        .hud-chip { background-color: #161616; color: #e5e7eb; border: 1px solid #2e2e2e; border-radius: 6px; padding: 4px 7px; font-size: 10px; font-weight: bold; }
        .hud-chip-btn { background-color: #161616; color: #f5f5f5; border: 1px solid #333333; border-radius: 6px; padding: 3px 7px; font-size: 10px; font-weight: bold; min-height: 26px; }
        .hud-toggle-btn { background-color: #161616; color: #a1a1aa; border: 1px solid #333333; border-radius: 6px; padding: 3px 7px; font-size: 10px; font-weight: bold; min-height: 26px; }
        .hud-toggle-btn:checked { background-color: rgba(251,191,36,0.18); color: #fbbf24; border-color: #fbbf24; }
        .vu-box { background-color: #111111; border: 1px solid #262626; border-radius: 6px; padding: 2px 5px; }
        .gear-btn { background-color: #161616; color: #e5e7eb; border: 1px solid #2e2e2e; border-radius: 6px; min-width: 30px; min-height: 26px; font-size: 14px; }
        .gear-btn:checked { color: #38bdf8; border-color: #38bdf8; }
        .settings-drawer { background-color: rgba(14,14,14,0.92); padding: 8px 10px; border-bottom: 1px solid #262626; }
        .chip-btn { background-color: #1b1b1b; color: #e5e7eb; border: 1px solid #303030; border-radius: 8px; padding: 5px 6px; font-size: 11px; font-weight: 600; }
        .chip-btn:checked { background-color: #1e293b; color: #38bdf8; border-color: #38bdf8; }
        .viewfinder { background-color: #000000; }
        .lens-pill { background-color: rgba(0,0,0,0.38); border: 1px solid rgba(255,255,255,0.28); border-radius: 9999px; padding: 2px 4px; }
        .lens-btn { background: transparent; background-image: none; border: none; color: rgba(255,255,255,0.78); min-width: 38px; min-height: 28px; border-radius: 9999px; padding: 0 8px; font-size: 11px; font-weight: 700; }
        .lens-btn:checked { background-color: rgba(255,255,255,0.92); color: #000000; }
        .rec-badge { background-color: rgba(220,38,38,0.92); color: #ffffff; border-radius: 12px; padding: 3px 12px; font-weight: bold; font-size: 11px; }
        .status-toast { background-color: rgba(0,0,0,0.72); color: #ffffff; border: 1px solid rgba(255,255,255,0.14); border-radius: 10px; padding: 4px 12px; font-size: 11px; }
        .pro-strip { background-color: #0b0b0b; border-top: 1px solid #222222; border-bottom: 1px solid #181818; padding: 6px 4px 4px 4px; }
        .lg-top-icon:disabled { opacity: 0.28; }
        .pro-tile { background: transparent; border: none; border-bottom: 2px solid transparent; border-radius: 0; padding: 4px 2px; }
        .pro-tile-active { border-bottom: 2px solid #38bdf8; background-color: rgba(56,189,248,0.08); }
        .pro-tile-hdr { font-size: 9px; color: #9ca3af; font-weight: 700; }
        .pro-tile-val { font-size: 12px; color: #f9fafb; font-weight: bold; }
        .pro-tile-active .pro-tile-val { color: #38bdf8; }
        .pro-scale-lbl { font-size: 10px; color: #9ca3af; font-weight: 700; }
        .pro-auto-btn { background-color: #1c1c1c; color: #38bdf8; border: 1px solid #334155; border-radius: 6px; padding: 2px 8px; font-size: 10px; font-weight: bold; }
        .mode-row { background-color: transparent; padding: 4px 0 4px 0; }
        .mode-tab { background: transparent; background-image: none; border: none; color: rgba(255,255,255,0.88); font-size: 12px; font-weight: 600; padding: 4px 10px; border-radius: 9999px; }
        .mode-tab-active { background-color: #ffffff; color: #000000; font-weight: 800; border-radius: 9999px; }
        .shutter-bar { background-color: transparent; padding: 6px 0 14px 0; }
        .gallery-btn { background-color: rgba(0,0,0,0.45); background-image: none; border: 2px solid rgba(255,255,255,0.85); border-radius: 9999px; padding: 1px; }
        .flip-btn { background-color: rgba(0,0,0,0.38); background-image: none; color: #ffffff; border: 1px solid rgba(255,255,255,0.28); border-radius: 9999px; min-width: 48px; min-height: 48px; padding: 0; font-size: 20px; }
        .shutter-circle { background-color: rgba(25,25,25,0.45); background-image: none; border: 3.5px solid #ffffff; border-radius: 9999px; min-width: 74px; min-height: 74px; padding: 0; }
        .shutter-video { background-color: #ef4444; background-image: none; border: 3.5px solid #ffffff; border-radius: 9999px; min-width: 74px; min-height: 74px; padding: 0; }
        .shutter-recording { background-color: #ef4444; background-image: none; border: 3.5px solid #ffffff; border-radius: 16px; min-width: 60px; min-height: 60px; padding: 0; }
        """
        prov = Gtk.CssProvider()
        prov.load_from_data(css)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def _show_status(self, msg: str, duration_ms: int = 2400):
        if self.status_lbl is None:
            return
        self.status_lbl.set_label(msg)
        self.status_lbl.set_visible(bool(msg) and not self.recording)
        if self._toast_timer_id is not None:
            GLib.source_remove(self._toast_timer_id)
            self._toast_timer_id = None
        if msg and duration_ms > 0 and not self.recording:
            self._toast_timer_id = GLib.timeout_add(duration_ms, self._hide_status)

    def _hide_status(self):
        self._toast_timer_id = None
        if self.status_lbl is not None:
            self.status_lbl.set_visible(False)
        return False

    def _refresh_gallery_thumb(self):
        if self.gallery_pic is None:
            return
        latest = find_latest_photo()
        if latest:
            try:
                tex = Gdk.Texture.new_from_filename(latest)
                self.gallery_pic.set_paintable(tex)
                return
            except Exception:
                pass
        self.gallery_pic.set_paintable(None)

    def _update_top_chips(self):
        cam = self.current_cam()
        self.sensor_lbl.set_label(cam["chip_label"])
        if self.aperture_lbl is not None:
            self.aperture_lbl.set_label(f"{cam['aperture']} · {cam['chip_label']}")
        if self.capture_mode == "video":
            vr = VIDEO_RES_OPTS[self.vres_idx][2]
            vc = VIDEO_CODECS[self.codec_idx][1]
            vf = self._effective_fps()
            self.res_chip_btn.set_label(f"{vr}{vf} · {vc}")
        else:
            self.res_chip_btn.set_label(self.current_mode()[2])

    def _update_pro_labels(self):
        cam = self.current_cam()
        vcm_ok = bool(self.subdevs.get(cam["vcm"])) if cam["vcm"] else False
        self.pro_val_lbls["wb"].set_label("AWB")
        self.pro_val_lbls["focus"].set_label(
            f"MF {self.pro_focus}" if (vcm_ok and self.pro_focus > 0) else ("AF" if vcm_ok else "FF")
        )
        self.pro_val_lbls["iso"].set_label(f"x{self.pro_iso}")
        self.pro_val_lbls["shutter"].set_label(fmt_exposure_shutter(self.pro_exp))
        self.pro_val_lbls["ev"].set_label(f"{self.pro_ev:+.1f}")

    def _select_pro_param(self, param: str):
        self.active_pro_param = param
        for k, b in self.pro_tile_btns.items():
            if k == param:
                b.add_css_class("pro-tile-active")
            else:
                b.remove_css_class("pro-tile-active")

        self._suppress_ctrl = True
        try:
            if param == "wb":
                self.pro_scale_lbl.set_label("AWB")
                self.pro_scale.set_sensitive(False)
                self.pro_scale.set_range(0, 1)
                self.pro_scale.set_value(0)
            elif param == "focus":
                cam = self.current_cam()
                vcm_ok = bool(self.subdevs.get(cam["vcm"])) if cam["vcm"] else False
                self.pro_scale_lbl.set_label("FOCUS")
                self.pro_scale.set_sensitive(vcm_ok)
                self.pro_scale.set_range(0, 1023)
                self.pro_scale.set_value(self.pro_focus)
            elif param == "iso":
                gmin, gmax, _ = self.ctrl_bounds["analogue_gain"]
                self.pro_scale_lbl.set_label("ISO")
                self.pro_scale.set_sensitive(True)
                self.pro_scale.set_range(gmin, gmax)
                self.pro_scale.set_value(self.pro_iso)
            elif param == "shutter":
                emin, emax, _ = self.ctrl_bounds["exposure"]
                self.pro_scale_lbl.set_label("SHUTT")
                self.pro_scale.set_sensitive(True)
                self.pro_scale.set_range(emin, emax)
                self.pro_scale.set_value(self.pro_exp)
            elif param == "ev":
                self.pro_scale_lbl.set_label("EV")
                self.pro_scale.set_sensitive(True)
                self.pro_scale.set_range(-20, 20)
                self.pro_scale.set_value(int(round(self.pro_ev * 10)))
        finally:
            self._suppress_ctrl = False

    def _on_pro_scale_changed(self, scale):
        if self._suppress_ctrl:
            return
        val = scale.get_value()
        cam = self.current_cam()
        sdev = self.subdevs.get(cam["sensor"])
        if self.active_pro_param == "focus":
            self.pro_focus = int(val)
            vcm_dev = self.subdevs.get(cam["vcm"]) if cam["vcm"] else None
            if vcm_dev:
                set_v4l2_ctrl(vcm_dev, "focus_absolute", self.pro_focus)
        elif self.active_pro_param == "iso":
            self.pro_iso = int(val)
            if sdev:
                set_v4l2_ctrl(sdev, "analogue_gain", self.pro_iso)
        elif self.active_pro_param == "shutter":
            self.pro_exp = int(val)
            if sdev:
                set_v4l2_ctrl(sdev, "exposure", self.pro_exp)
        elif self.active_pro_param == "ev":
            self.pro_ev = val / 10.0
            emin, emax, edef = self.ctrl_bounds["exposure"]
            adj = int(max(emin, min(emax, edef * (2.0 ** self.pro_ev))))
            self.pro_exp = adj
            if sdev:
                set_v4l2_ctrl(sdev, "exposure", adj)
        self._update_pro_labels()

    def _on_pro_reset(self, _btn):
        cam = self.current_cam()
        sdev = self.subdevs.get(cam["sensor"])
        self.ctrl_bounds = read_ctrl_bounds(sdev)
        self.pro_focus = 0
        self.pro_iso = self.ctrl_bounds["analogue_gain"][2]
        self.pro_exp = self.ctrl_bounds["exposure"][2]
        self.pro_ev = 0.0
        if sdev:
            set_v4l2_ctrl(sdev, "analogue_gain", self.pro_iso)
            set_v4l2_ctrl(sdev, "exposure", self.pro_exp)
        vcm_dev = self.subdevs.get(cam["vcm"]) if cam["vcm"] else None
        if vcm_dev:
            set_v4l2_ctrl(vcm_dev, "focus_absolute", 0)
        self._update_pro_labels()
        self._select_pro_param(self.active_pro_param)

    def _sync_camera_controls(self):
        cam = self.current_cam()
        self.mode_idx = min(self.mode_idx, len(cam["modes"]) - 1)
        self.flash_btn.set_sensitive(bool(cam["flash"]))
        if not cam["flash"] and self.flash_mode != 0:
            self.flash_mode = 0
            self.flash_btn.set_label("⚡")
            set_flash_brightness(0)

        sdev = self.subdevs.get(cam["sensor"])
        self.ctrl_bounds = read_ctrl_bounds(sdev)
        self.pro_iso = self.ctrl_bounds["analogue_gain"][2]
        self.pro_exp = self.ctrl_bounds["exposure"][2]
        self.pro_focus = 0
        self.pro_ev = 0.0
        self._update_top_chips()
        self._update_pro_labels()
        if self.pro_strip.get_visible():
            self._select_pro_param(self.active_pro_param)

    def _stop_preview(self):
        if self.preview_pipe is not None:
            pipe = self.preview_pipe
            self.preview_pipe = None
            try:
                pipe.set_state(Gst.State.NULL)
                pipe.get_state(1 * Gst.SECOND)
            except Exception:
                pass

    def _start_meter(self):
        self._stop_meter()
        if self.recording:
            return
        try:
            pipe = Gst.parse_launch(
                "pulsesrc ! audioconvert ! level name=audlvl post-messages=true interval=75000000 ! fakesink sync=false"
            )
            bus = pipe.get_bus()
            bus.add_signal_watch()
            bus.connect("message::element", self._on_bus_level)
            pipe.set_state(Gst.State.PLAYING)
            self.meter_pipe = pipe
        except Exception:
            self.meter_pipe = None

    def _stop_meter(self):
        if self.meter_pipe is not None:
            pipe = self.meter_pipe
            self.meter_pipe = None
            try:
                pipe.set_state(Gst.State.NULL)
            except Exception:
                pass
        self._vu_levels = [-60.0, -60.0]
        if self.vu_area is not None:
            self.vu_area.queue_draw()

    def _on_bus_level(self, _bus, msg):
        st = msg.get_structure()
        if st is None or st.get_name() != "level":
            return
        try:
            rms = st.get_value("rms")
            if rms and len(rms) >= 2:
                self._vu_levels = [float(rms[0]), float(rms[1])]
            elif rms and len(rms) == 1:
                self._vu_levels = [float(rms[0]), float(rms[0])]
            if self.vu_area is not None:
                GLib.idle_add(self.vu_area.queue_draw)
        except Exception:
            pass

    def _on_hist_sample(self, sink):
        sample = sink.emit("pull-sample")
        if sample is None or not self.hist_visible:
            return Gst.FlowReturn.OK
        now = time.monotonic()
        if now - self._hist_last_ts < 0.16:
            return Gst.FlowReturn.OK
        self._hist_last_ts = now
        buf = sample.get_buffer()
        if buf is None:
            return Gst.FlowReturn.OK
        ok, mapinfo = buf.map(Gst.MapFlags.READ)
        if not ok:
            return Gst.FlowReturn.OK
        try:
            self._hist_data = compute_rgb_histogram(bytes(mapinfo.data))
        finally:
            buf.unmap(mapinfo)
        if self.hist_area is not None:
            GLib.idle_add(self.hist_area.queue_draw)
        return Gst.FlowReturn.OK

    def _start_preview(self):
        if self.recording or self._busy:
            return False
        self._stop_preview()
        cam = self.current_cam()
        video_dir = ROTATIONS[self.rot_idx][0]
        flip_el = "glvideoflip"
        if cam["key"] == "front":
            flip_chain = f"{flip_el} video-direction={video_dir} ! {flip_el} video-direction=horiz"
            cpu_flip = f"videoflip video-direction={video_dir} ! videoflip video-direction=horiz"
        else:
            flip_chain = f"{flip_el} video-direction={video_dir}"
            cpu_flip = f"videoflip video-direction={video_dir}"

        if self.zoom_2x and cam["key"] == "main":
            zc = crop_filter(1280, 720, True)
            desc = (
                f'libcamerasrc camera-name="{cam["camera_id"]}" ! '
                f"video/x-raw,width=1280,height=720 ! "
                f"queue leaky=downstream max-size-buffers=1 ! "
                f"videoconvert ! {zc}{cpu_flip} ! "
                f"videoconvert ! gtk4paintablesink name=sink sync=false"
            )
        elif self.hist_visible or self.capture_mode == "pro":
            desc = (
                f'libcamerasrc camera-name="{cam["camera_id"]}" ! '
                f"video/x-raw,width=1280,height=720 ! "
                f"queue leaky=downstream max-size-buffers=1 ! "
                f"tee name=pt "
                f"pt. ! queue leaky=downstream max-size-buffers=1 ! "
                f"glupload ! glcolorconvert ! {flip_chain} ! "
                f"gtk4paintablesink name=sink sync=false "
                f"pt. ! queue leaky=downstream max-size-buffers=1 ! videoconvert ! videoscale ! "
                f"video/x-raw,format=RGB,width=64,height=36 ! "
                f"appsink name=hsink emit-signals=true max-buffers=1 drop=true sync=false"
            )
        else:
            desc = (
                f'libcamerasrc camera-name="{cam["camera_id"]}" ! '
                f"video/x-raw,width=1280,height=720 ! "
                f"queue leaky=downstream max-size-buffers=1 ! "
                f"glupload ! glcolorconvert ! {flip_chain} ! "
                f"gtk4paintablesink name=sink sync=false"
            )
        try:
            pipe = Gst.parse_launch(desc)
            sink = pipe.get_by_name("sink")
            if sink is not None:
                self.picture.set_paintable(sink.get_property("paintable"))
            hsink = pipe.get_by_name("hsink")
            if hsink is not None:
                hsink.connect("new-sample", self._on_hist_sample)
            self.preview_pipe = pipe

            def _async_play(p=pipe):
                ret = p.set_state(Gst.State.PLAYING)
                if ret == Gst.StateChangeReturn.FAILURE:
                    p.set_state(Gst.State.NULL)
                    GLib.idle_add(self._show_status, t("err_preview"), 3000)

            threading.Thread(target=_async_play, daemon=True).start()
        except Exception as exc:
            self._show_status(f"{t('err_preview')}: {exc}", 3500)
        return False

    def _on_res_chip_clicked(self, _btn):
        if self.recording:
            return
        if self.capture_mode == "video":
            self.vres_idx = (self.vres_idx + 1) % len(VIDEO_RES_OPTS)
            self.vres_btn.set_label(VIDEO_RES_OPTS[self.vres_idx][2])
        else:
            modes = self.current_cam()["modes"]
            self.mode_idx = (self.mode_idx + 1) % len(modes)
        self._update_top_chips()

    def _on_lens_selected(self, key: str, btn):
        if self.recording or self._busy:
            if btn is not None:
                btn.set_active(
                    (key == "0.5x" and self.cam_idx == 1)
                    or (key == "1x" and self.cam_idx == 0 and not self.zoom_2x)
                    or (key == "2x" and self.cam_idx == 0 and self.zoom_2x)
                )
            return
        for k, b in self.lens_btns.items():
            b.set_active(k == key)
        if key == "0.5x":
            self.zoom_2x = False
            self.cam_idx = 1
            self.last_rear_idx = 1
        elif key == "1x":
            self.zoom_2x = False
            self.cam_idx = 0
            self.last_rear_idx = 0
        else:
            self.zoom_2x = True
            self.cam_idx = 0
            self.last_rear_idx = 0
        self.mode_idx = 0
        self._sync_camera_controls()
        self._start_preview()

    def _on_settings_toggled(self, btn):
        self.settings_visible = btn.get_active()
        self.settings_box.set_visible(self.settings_visible)

    def _on_grid_toggled(self, btn):
        self.grid_visible = btn.get_active()
        self.grid_area.set_visible(self.grid_visible)
        if self.grid_visible:
            self.grid_area.queue_draw()

    def _on_hist_toggled(self, btn):
        self.hist_visible = btn.get_active()
        self.hist_area.set_visible(self.hist_visible)
        if not self.recording and not self._busy:
            self._start_preview()

    def _on_reticle_toggled(self, btn):
        self.reticle_visible = btn.get_active()
        self.reticle_area.set_visible(self.reticle_visible)

    def _set_capture_mode(self, mode: str):
        if self.recording:
            return
        self.capture_mode = mode
        for k, b in self.mode_tab_btns.items():
            if k == mode:
                b.add_css_class("mode-tab-active")
            else:
                b.remove_css_class("mode-tab-active")

        is_pro = mode == "pro"
        is_video = mode == "video"
        self.pro_strip.set_visible(is_pro)
        self.hist_area.set_visible(is_pro or self.hist_visible)
        if self.aperture_lbl is not None:
            self.aperture_lbl.set_visible(is_pro)
        if self.vu_overlay is not None:
            self.vu_overlay.set_visible(is_video)
        if is_pro:
            self._select_pro_param(self.active_pro_param)

        self.shutter_btn.remove_css_class("shutter-circle")
        self.shutter_btn.remove_css_class("shutter-video")
        self.shutter_btn.remove_css_class("shutter-recording")
        self.shutter_btn.add_css_class("shutter-video" if is_video else "shutter-circle")

        self._update_top_chips()
        if is_video:
            self._start_meter()
        else:
            self._stop_meter()

    def _on_primary_shutter(self, _btn):
        if self.recording:
            self._on_toggle_video(_btn)
            return
        if self._countdown_id is not None:
            GLib.source_remove(self._countdown_id)
            self._countdown_id = None
            self.countdown_lbl.set_visible(False)
            return
        sec = self.timer_opts[self.timer_idx]
        if sec > 0 and self.capture_mode != "video":
            self.countdown_left = sec
            self.countdown_lbl.set_label(str(self.countdown_left))
            self.countdown_lbl.set_visible(True)
            self._countdown_id = GLib.timeout_add(1000, self._tick_countdown)
            return
        if self.capture_mode == "video":
            self._on_toggle_video(_btn)
        else:
            self._on_take_photo(_btn)

    def _tick_countdown(self):
        self.countdown_left -= 1
        if self.countdown_left > 0:
            self.countdown_lbl.set_label(str(self.countdown_left))
            return True
        self._countdown_id = None
        self.countdown_lbl.set_visible(False)
        self._on_take_photo(None)
        return False

    def _on_flip_camera(self, _btn):
        if self.recording or self._busy:
            return
        if self.cam_idx == 2:
            self.cam_idx = self.last_rear_idx
            self.lens_pill.set_visible(True)
        else:
            self.last_rear_idx = self.cam_idx
            self.zoom_2x = False
            self.cam_idx = 2
            self.lens_pill.set_visible(False)
        self.mode_idx = 0
        self._sync_camera_controls()
        self._start_preview()

    def _draw_grid(self, _area, cr, width, height, _data):
        cr.set_source_rgba(1.0, 1.0, 1.0, 0.28)
        cr.set_line_width(1.0)
        for i in (1, 2):
            x = width * i / 3.0
            y = height * i / 3.0
            cr.move_to(x, 0)
            cr.line_to(x, height)
            cr.move_to(0, y)
            cr.line_to(width, y)
        cr.stroke()

    def _on_timer_cycle(self, _btn):
        if self.recording or self._busy:
            return
        self.timer_idx = (self.timer_idx + 1) % len(self.timer_opts)
        sec = self.timer_opts[self.timer_idx]
        self.timer_btn.set_label("⏱" if sec == 0 else f"⏱{sec}s")
        self._show_status("Temporizador: Off" if sec == 0 else f"Temporizador: {sec} s", 1200)

    def _on_hdr_toggled(self, btn):
        self.hdr_enabled = btn.get_active()
        self._show_status("HDR ON (3 exp)" if self.hdr_enabled else "HDR OFF", 1200)

    def _on_aspect_toggle(self, _btn):
        if self.recording:
            return
        self.aspect_16_9 = not self.aspect_16_9
        self.aspect_btn.set_label("16:9" if self.aspect_16_9 else "4:3")
        modes = self.current_cam()["modes"]
        target = "16:9" if self.aspect_16_9 else "4:3"
        for i, (_w, _h, lbl) in enumerate(modes):
            if target in lbl:
                self.mode_idx = i
                break
        self._update_top_chips()

    def _on_hist_clicked(self, _gesture, _n_press, _x, _y):
        self.hist_rgb_mode = not self.hist_rgb_mode
        self.hist_area.queue_draw()
        self._show_status("Histograma: RGB" if self.hist_rgb_mode else "Histograma: Luma", 1100)

    def _on_viewfinder_tap(self, _gesture, _n_press, x, y):
        if self.recording:
            return
        self._tap_focus_xy = (x, y)
        self.reticle_area.set_visible(True)
        self.reticle_area.queue_draw()
        if self._tap_focus_timer is not None:
            GLib.source_remove(self._tap_focus_timer)
        self._tap_focus_timer = GLib.timeout_add(2000, self._clear_tap_focus)
        # Gentle real VCM focus nudge on tap when camera has actuator
        cam = self.current_cam()
        vcm_dev = self.subdevs.get(cam["vcm"]) if cam["vcm"] else None
        if vcm_dev:
            # Map vertical tap ratio roughly to close-mid-far VCM step
            h = max(1.0, self.picture.get_height())
            pos = int(max(80, min(900, 120 + (y / h) * 700)))
            self.pro_focus = pos
            set_v4l2_ctrl(vcm_dev, "focus_absolute", pos)
            self._update_pro_labels()

    def _clear_tap_focus(self):
        self._tap_focus_timer = None
        self._tap_focus_xy = None
        self.reticle_area.set_visible(self.reticle_visible)
        self.reticle_area.queue_draw()
        return False

    def _draw_reticle(self, _area, cr, width, height, _data):
        if self._tap_focus_xy is not None:
            tx, ty = self._tap_focus_xy
            half = 28.0
            corner = 10.0
            cr.set_source_rgba(0.98, 0.80, 0.08, 0.92)
            cr.set_line_width(1.8)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    px, py = tx + sx * half, ty + sy * half
                    cr.move_to(px, py)
                    cr.line_to(px - sx * corner, py)
                    cr.move_to(px, py)
                    cr.line_to(px, py - sy * corner)
            cr.stroke()
            cr.arc(tx, ty, 2.5, 0, 6.2831853)
            cr.fill()
        if not self.reticle_visible:
            return
        cx, cy = width / 2.0, height / 2.0
        r = 34.0
        # Outer cyan ring
        cr.set_source_rgba(0.22, 0.74, 0.97, 0.65)
        cr.set_line_width(1.4)
        cr.arc(cx, cy, r, 0, 6.2831853)
        cr.stroke()
        # Green crosshair ticks
        cr.set_source_rgba(0.29, 0.87, 0.50, 0.85)
        cr.set_line_width(1.6)
        cr.move_to(cx - r - 12, cy)
        cr.line_to(cx - 10, cy)
        cr.move_to(cx + 10, cy)
        cr.line_to(cx + r + 12, cy)
        cr.move_to(cx, cy - r - 6)
        cr.line_to(cx, cy - 10)
        cr.move_to(cx, cy + 10)
        cr.line_to(cx, cy + r + 6)
        cr.stroke()
        # Center circle dot
        cr.set_source_rgba(0.95, 0.98, 1.0, 0.9)
        cr.arc(cx, cy, 4.0, 0, 6.2831853)
        cr.stroke()

    def _draw_histogram(self, _area, cr, width, height, _data):
        # Translucent dark card
        cr.set_source_rgba(0.05, 0.06, 0.08, 0.62)
        cr.rectangle(0, 0, width, height)
        cr.fill()
        cr.set_source_rgba(1.0, 1.0, 1.0, 0.16)
        cr.set_line_width(1.0)
        cr.rectangle(0.5, 0.5, width - 1, height - 1)
        cr.stroke()

        r_vals, g_vals, b_vals = self._hist_data
        n = len(r_vals)
        pad_x = 3.0
        pad_y = 3.0
        plot_w = max(1.0, width - 2 * pad_x)
        plot_h = max(1.0, height - 2 * pad_y)
        dx = plot_w / max(1, n - 1)

        if self.hist_rgb_mode:
            series = (
                (b_vals, (0.23, 0.51, 0.96, 0.50)),
                (g_vals, (0.13, 0.77, 0.37, 0.50)),
                (r_vals, (0.94, 0.27, 0.27, 0.55)),
            )
        else:
            luma = [(r_vals[i] + g_vals[i] + b_vals[i]) / 3.0 for i in range(n)]
            series = ((luma, (0.92, 0.94, 0.96, 0.75)),)

        for vals, rgba in series:
            cr.set_source_rgba(*rgba)
            cr.move_to(pad_x, height - pad_y)
            for i, v in enumerate(vals):
                cr.line_to(pad_x + i * dx, height - pad_y - v * plot_h)
            cr.line_to(pad_x + plot_w, height - pad_y)
            cr.close_path()
            cr.fill()

    def _draw_vu(self, _area, cr, width, height, _data):
        segs = 14
        gap = 2.0
        seg_w = max(1.5, (width - gap * (segs - 1)) / segs)
        bar_h = max(3.0, (height - 4.0) / 2.0)
        for ch in (0, 1):
            db = max(-60.0, min(0.0, self._vu_levels[ch]))
            lit = int(round(((db + 60.0) / 60.0) * segs))
            y = 1.0 + ch * (bar_h + 2.0)
            for s in range(segs):
                x = s * (seg_w + gap)
                if s < lit:
                    if s >= segs - 2:
                        cr.set_source_rgba(0.94, 0.27, 0.27, 0.95)
                    elif s >= segs - 5:
                        cr.set_source_rgba(0.98, 0.80, 0.08, 0.95)
                    else:
                        cr.set_source_rgba(0.20, 0.85, 0.45, 0.95)
                else:
                    cr.set_source_rgba(0.22, 0.24, 0.28, 0.45)
                cr.rectangle(x, y, seg_w, bar_h)
                cr.fill()

    def _on_open_gallery(self, _btn):
        os.makedirs(PHOTO_DIR, exist_ok=True)
        try:
            subprocess.Popen(["xdg-open", PHOTO_DIR])
        except Exception as exc:
            self._show_status(str(exc), 2500)

    def _on_vres_cycle(self, _btn):
        self.vres_idx = (self.vres_idx + 1) % len(VIDEO_RES_OPTS)
        self.vres_btn.set_label(VIDEO_RES_OPTS[self.vres_idx][2])
        self._update_top_chips()

    def _effective_fps(self) -> int:
        # 720p, 1080p (M[8]) and 4K (M[7]) all verified live at 60 fps via Venus HW
        return self.vfps_opts[self.vfps_idx]

    def _on_vfps_cycle(self, _btn):
        self.vfps_idx = (self.vfps_idx + 1) % len(self.vfps_opts)
        self.vfps_btn.set_label(f"{self.vfps_opts[self.vfps_idx]} fps")
        self._update_top_chips()

    def _on_codec_cycle(self, _btn):
        self.codec_idx = (self.codec_idx + 1) % len(VIDEO_CODECS)
        self.codec_btn.set_label(VIDEO_CODECS[self.codec_idx][1])
        self._update_top_chips()

    def _on_flash_cycle(self, _btn):
        if not self.current_cam()["flash"]:
            return
        self.flash_mode = (self.flash_mode + 1) % 3
        if self.flash_mode == 0:
            self.flash_btn.set_label("⚡")
            set_flash_brightness(0)
            self._show_status(t("flash_off"), 1400)
        elif self.flash_mode == 1:
            self.flash_btn.set_label("🔦")
            set_flash_brightness(90)
            self._show_status(t("flash_torch"), 1400)
        else:
            self.flash_btn.set_label("⚡A")
            set_flash_brightness(0)
            self._show_status(t("flash_auto"), 1400)

    def _on_mic_toggle(self, _btn):
        self.asmr_mic = not self.asmr_mic
        switch_pipewire_mic(self.asmr_mic)
        self.mic_btn.set_label(t("mic_asmr") if self.asmr_mic else t("mic_std"))

    def _on_take_photo(self, _btn):
        if self._busy or self.recording:
            return
        self._busy = True
        self.shutter_btn.set_sensitive(False)
        is_night = self.capture_mode == "night"
        is_hdr = self.hdr_enabled and not is_night
        if is_night:
            self._show_status(t("capturing_night"), 0)
        elif is_hdr:
            self._show_status(t("capturing_hdr"), 0)
        else:
            self._show_status(t("capturing"), 0)

        cam = self.current_cam()
        sdev = self.subdevs.get(cam["sensor"])
        bounds = read_ctrl_bounds(sdev)
        emin, emax, edef = bounds["exposure"]
        gmin, gmax, gdef = bounds["analogue_gain"]
        w, h, _ = self.current_mode()
        use_flash = cam["flash"] and self.flash_mode == 2 and not is_night
        restore_torch = 90 if (cam["flash"] and self.flash_mode == 1) else 0
        do_crop = self.zoom_2x and cam["key"] == "main"

        stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        prefix = "NIGHT" if is_night else ("HDR" if is_hdr else "IMG")
        out_path = os.path.join(PHOTO_DIR, f"{prefix}_{stamp}.jpg")
        video_dir = ROTATIONS[self.rot_idx][0]

        self._stop_preview()

        def worker():
            err = None
            try:
                if use_flash:
                    set_flash_brightness(255)
                if is_hdr or is_night:
                    os.makedirs(PHOTO_DIR, exist_ok=True)
                    with tempfile.TemporaryDirectory() as td:
                        frames = []
                        if is_hdr:
                            exps = [
                                max(emin, int(edef * 0.45)),
                                edef,
                                min(emax, int(edef * 2.1)),
                            ]
                            for idx, ev_exp in enumerate(exps):
                                if sdev:
                                    set_v4l2_ctrl(sdev, "exposure", ev_exp)
                                fp = os.path.join(td, f"h{idx}.jpg")
                                time.sleep(0.22)
                                capture_still_jpeg(
                                    cam["camera_id"], w, h, fp,
                                    settle_frames=4, video_dir=video_dir, zoom_2x=do_crop,
                                )
                                frames.append(fp)
                            fuse_hdr_images(frames, out_path)
                        else:
                            if sdev:
                                set_v4l2_ctrl(sdev, "exposure", emax)
                                set_v4l2_ctrl(sdev, "analogue_gain", min(gmax, max(8, gdef)))
                            for idx in range(3):
                                fp = os.path.join(td, f"n{idx}.jpg")
                                time.sleep(0.22)
                                capture_still_jpeg(
                                    cam["camera_id"], w, h, fp,
                                    settle_frames=4, video_dir=video_dir, zoom_2x=do_crop,
                                )
                                frames.append(fp)
                            stack_night_images(frames, out_path)
                    if sdev:
                        set_v4l2_ctrl(sdev, "exposure", edef)
                        set_v4l2_ctrl(sdev, "analogue_gain", gdef)
                else:
                    last_exc = None
                    for attempt in range(10):
                        time.sleep(0.25)
                        try:
                            capture_still_jpeg(
                                cam["camera_id"], w, h, out_path,
                                settle_frames=8, video_dir=video_dir, zoom_2x=do_crop,
                            )
                            last_exc = None
                            break
                        except Exception as exc:
                            last_exc = exc
                            msg = str(exc).lower()
                            if attempt < 9 and any(
                                k in msg for k in ("busy", "failed to start", "timeout", "no camera", "pipeline")
                            ):
                                continue
                            raise
                    if last_exc is not None:
                        raise last_exc
            except Exception as exc:
                err = str(exc)
            finally:
                if use_flash:
                    set_flash_brightness(restore_torch)
                GLib.idle_add(self._on_photo_done, out_path, err, prefix)

        threading.Thread(target=worker, daemon=True).start()

    def _on_photo_done(self, out_path: str, err, prefix: str = "IMG"):
        self._busy = False
        self.shutter_btn.set_sensitive(True)
        self._start_preview()
        if err:
            self._show_status(t("err_capture", err=err), 3500)
        else:
            self._refresh_gallery_thumb()
            key = "saved_hdr" if prefix == "HDR" else ("saved_night" if prefix == "NIGHT" else "saved_photo")
            self._show_status(t(key, name=os.path.basename(out_path)), 2600)
        return False

    def _on_toggle_video(self, _btn):
        if self._busy:
            return
        if not self.recording:
            self._start_recording()
        else:
            self._stop_recording()

    def _start_recording(self):
        cam = self.current_cam()
        stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        self.rec_path = os.path.join(VIDEO_DIR, f"VID_{stamp}.mp4")

        self._stop_meter()
        self._stop_preview()
        time.sleep(0.15)
        try:
            vw, vh, _ = VIDEO_RES_OPTS[self.vres_idx]
            vf = self._effective_fps()
            # Front sensor max is 3640x2736 (<4K); ultrawide cannot sustain 4K60 safely (CAM-02)
            if cam["key"] == "front" and vw > 1920:
                vw, vh = 1920, 1080
                self._show_status("Frontal limitada a 1080p", 2000)
            if cam["key"] == "ultrawide" and vw >= 3840 and vf > 30:
                vf = 30
            codec_id = VIDEO_CODECS[self.codec_idx][0]
            pipe = build_video_record_pipeline(
                cam["camera_id"],
                self.rec_path,
                headless=False,
                video_dir=ROTATIONS[self.rot_idx][0],
                width=vw,
                height=vh,
                fps=vf,
                codec=codec_id,
                with_meter=True,
                mirror=(cam["key"] == "front"),
            )
            bus = pipe.get_bus()
            bus.add_signal_watch()
            bus.connect("message::element", self._on_bus_level)
            bus.connect("message::error", self._on_record_bus_error)
            sink = pipe.get_by_name("sink")
            if sink is not None:
                self.picture.set_paintable(sink.get_property("paintable"))
            ret = pipe.set_state(Gst.State.PLAYING)
            if ret == Gst.StateChangeReturn.FAILURE:
                pipe.set_state(Gst.State.NULL)
                self._show_status(t("err_preview"), 3000)
                self._start_preview()
                return
            self.record_pipe = pipe
            self.recording = True
            self.rec_start = time.monotonic()
            self.shutter_btn.set_sensitive(True)
            self.shutter_btn.remove_css_class("shutter-circle")
            self.shutter_btn.remove_css_class("shutter-video")
            self.shutter_btn.add_css_class("shutter-recording")
            self.status_lbl.set_visible(False)
            self.rec_badge.set_label(
                f"● REC 00:00 · {VIDEO_RES_OPTS[self.vres_idx][2]} {VIDEO_CODECS[self.codec_idx][1]}"
            )
            self.rec_badge.set_visible(True)
            self.rec_timer_id = GLib.timeout_add(500, self._tick_rec_timer)
        except Exception as exc:
            self._show_status(t("err_capture", err=exc), 3500)
            self._start_preview()

    def _tick_rec_timer(self):
        if not self.recording:
            return False
        sec = int(time.monotonic() - self.rec_start)
        mmss = f"{sec // 60:02d}:{sec % 60:02d}"
        dot = "●" if int(time.monotonic() * 2) % 2 == 0 else "○"
        self.rec_badge.set_label(
            f"{dot} REC {mmss} · {VIDEO_RES_OPTS[self.vres_idx][2]} {VIDEO_CODECS[self.codec_idx][1]}"
        )
        return True

    def _on_record_bus_error(self, _bus, msg):
        err, dbg = msg.parse_error()
        GLib.idle_add(self._abort_recording_on_error, f"{err.message}")

    def _abort_recording_on_error(self, err_msg: str):
        if self.recording:
            self._stop_recording()
        self._show_status(t("err_capture", err=err_msg), 3500)
        return False

    def _stop_recording(self):
        if not self.recording:
            return
        self.recording = False
        if self.rec_timer_id is not None:
            GLib.source_remove(self.rec_timer_id)
            self.rec_timer_id = None
        stop_recording_pipeline(self.record_pipe)
        self.record_pipe = None
        self.rec_badge.set_visible(False)
        self.shutter_btn.remove_css_class("shutter-recording")
        self.shutter_btn.add_css_class("shutter-video" if self.capture_mode == "video" else "shutter-circle")
        self.shutter_btn.set_sensitive(True)
        self._start_preview()
        if self.capture_mode == "video":
            self._start_meter()
        if self.rec_path and os.path.exists(self.rec_path) and os.path.getsize(self.rec_path) < 1024:
            try:
                os.remove(self.rec_path)
            except OSError:
                pass
            self._show_status(t("err_capture", err="archivo de video vacío (0 B)"), 3500)
            return
        self._show_status(t("saved_video", name=os.path.basename(self.rec_path)), 3000)

    def _lock_portrait_rotation(self):
        def _parse_rot(text: str):
            clean = re.sub(r"\x1b\[[0-9;]*m", "", text)
            for line in clean.splitlines():
                if "Rotation:" in line:
                    return line.split(":", 1)[1].strip()
            return None

        def _guard_loop():
            try:
                out = subprocess.check_output(["kscreen-doctor", "-o"], text=True, timeout=3, stderr=subprocess.DEVNULL)
                self._prev_rotation = _parse_rot(out)
                if self._prev_rotation != "1":
                    subprocess.run(
                        ["kscreen-doctor", "output.DSI-1.rotation.none"],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3,
                    )
            except Exception:
                self._prev_rotation = None
            while not self._rot_stop.wait(2.5):
                try:
                    out = subprocess.check_output(["kscreen-doctor", "-o"], text=True, timeout=2, stderr=subprocess.DEVNULL)
                    if _parse_rot(out) not in (None, "1"):
                        subprocess.run(
                            ["kscreen-doctor", "output.DSI-1.rotation.none"],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2,
                        )
                except Exception:
                    pass

        self._rot_stop.clear()
        self._rot_thread = threading.Thread(target=_guard_loop, daemon=True)
        self._rot_thread.start()

    def _restore_rotation(self):
        self._rot_stop.set()
        if not self._prev_rotation or self._prev_rotation == "1":
            return
        rot_map = {"1": "none", "2": "left", "4": "inverted", "8": "right"}
        target = rot_map.get(self._prev_rotation)
        if target:
            try:
                subprocess.run(
                    ["kscreen-doctor", f"output.DSI-1.rotation.{target}"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3,
                )
            except Exception:
                pass

    def _on_close(self, _win):
        if self.recording:
            self._stop_recording()
        self._stop_meter()
        self._stop_preview()
        set_flash_brightness(0)
        self._restore_rotation()
        return False


def run_self_test() -> int:
    """Headless verification of subdevs, VCM focus, JPEG photo and Venus H.264 MP4."""
    print("=== V60 PRO CAMERA SELF-TEST ===")
    subdevs = discover_subdevs()
    print("Subdevs:", subdevs)
    for req in ("s5kgw1", "s5k3m5", "s5k3j1", "lc898217xc", "dw9807"):
        if req not in subdevs:
            print(f"FAIL: missing subdev {req}")
            return 1

    bounds = read_ctrl_bounds(subdevs["s5kgw1"])
    print("s5kgw1 bounds:", bounds)

    for vcm in ("lc898217xc", "dw9807"):
        if not (set_v4l2_ctrl(subdevs[vcm], "focus_absolute", 512) and
                set_v4l2_ctrl(subdevs[vcm], "focus_absolute", 0)):
            print(f"FAIL: VCM {vcm} focus write")
            return 1
    print("VCM focus write OK (512 -> 0)")

    set_flash_brightness(0)
    with tempfile.TemporaryDirectory() as tmp:
        jpg_path = os.path.join(tmp, "test.jpg")
        capture_still_jpeg(CAMERAS[0]["camera_id"], 4616, 3468, jpg_path, settle_frames=8, video_dir="90l")
        with open(jpg_path, "rb") as fp:
            jdata = fp.read()
        hdr = jdata[:4]
        jsize = len(jdata)
        print(f"Photo JPEG OK: {jsize} bytes, header={hdr.hex()}")
        if jsize < 10240 or hdr[:2] != b"\xff\xd8":
            print("FAIL: invalid JPEG")
            return 1

        mp4_path = os.path.join(tmp, "test.mp4")
        pipe = build_video_record_pipeline(CAMERAS[0]["camera_id"], mp4_path, headless=True, video_dir="90l", width=1920, height=1080)
        ret = pipe.set_state(Gst.State.PLAYING)
        if ret == Gst.StateChangeReturn.FAILURE:
            pipe.set_state(Gst.State.NULL)
            print("FAIL: video pipeline failed")
            return 1
        time.sleep(2.2)
        stop_recording_pipeline(pipe)
        with open(mp4_path, "rb") as fp:
            mhdr = fp.read(12)
        msize = os.path.getsize(mp4_path)
        print(f"Video MP4 OK: {msize} bytes, box={mhdr[4:8]}")
        if msize < 10240 or mhdr[4:8] != b"ftyp":
            print("FAIL: invalid MP4")
            return 1

    set_flash_brightness(0)
    fb = get_flash_brightness()
    print("Flash final brightness:", fb)
    if fb != 0:
        print("FAIL: flash brightness non-zero")
        return 1
    print("ALL SELF-TESTS PASSED")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="LG V60 Pro Camera")
    parser.add_argument("--self-test", action="store_true", help="Run headless hardware self-test")
    args = parser.parse_args()

    app_ref = [None]

    def _sig_clean(_signum, _frame):
        set_flash_brightness(0)
        if app_ref[0] is not None:
            GLib.idle_add(app_ref[0].quit)
        else:
            raise SystemExit(0)

    signal.signal(signal.SIGINT, _sig_clean)
    signal.signal(signal.SIGTERM, _sig_clean)

    if args.self_test:
        return run_self_test()

    app = V60CameraApp()
    app_ref[0] = app
    try:
        return app.run([])
    finally:
        set_flash_brightness(0)


if __name__ == "__main__":
    raise SystemExit(main())
