#!/usr/bin/env python3
"""Cámara Pro V60 / V60 Pro Camera — Interfaz nativa GTK4 + libcamera/PipeWire + Venus H.264.

Expone controles reales del hardware del LG V60 ThinQ (timelm):
- Cambio entre las 3 cámaras (Principal 16 MP + OIS, Ultra-Gran Angular 13 MP, Frontal 10 MP)
- Selección de resolución multi-modo (4616x3468, 4616x2600, 2312x1304, 4208x3120, 3648x2736, etc.)
- Modo PRO manual: Enfoque VCM (0..1023), Ganancia ISO (1..16) y Exposición vía V4L2 subdevs
- Control de Flash / Linterna (white:flash) y selector de micrófono (Estándar / ASMR Hi-Fi Estéreo)
- Captura de fotos JPEG a resolución completa y grabación de video MP4 con v4l2h264enc (Venus)
"""

import argparse
import datetime
import fcntl
import glob
import os
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time

from v60_i18n import detect_lang

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
gi.require_version("Gst", "1.0")
from gi.repository import Gdk, GLib, Gst, Gtk

Gst.init(None)

FLASH_DIR = "/sys/class/leds/white:flash"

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
        "vcm": "lc898217xc",
        "flash": True,
        "camera_id": "/base/soc@0/cci@ac4f000/i2c-bus@0/camera@3d",
        "node": "libcamera_input._base_soc_0_cci_ac4f000_i2c-bus_0_camera_3d",
        "label_es": "1x 64MP→16MP OIS",
        "label_en": "1x 64MP→16MP OIS",
        "modes": [
            (4616, 3468, "16 MP (4:3)"),
            (4616, 2600, "4K+ (16:9)"),
            (3840, 2160, "4K (16:9)"),
            (1920, 1080, "FHD (16:9)"),
        ],
    },
    {
        "key": "ultrawide",
        "sensor": "s5k3m5",
        "vcm": None,
        "flash": False,
        "camera_id": "/base/soc@0/cci@ac4f000/i2c-bus@1/camera@10",
        "node": "libcamera_input._base_soc_0_cci_ac4f000_i2c-bus_1_camera_10",
        "label_es": "0.5x Ultra 13MP",
        "label_en": "0.5x Ultra 13MP",
        "modes": [
            (4208, 3120, "13 MP (4:3)"),
            (3840, 2160, "4K (16:9)"),
            (2104, 1184, "HD (16:9)"),
        ],
    },
    {
        "key": "front",
        "sensor": "s5k3j1",
        "vcm": "dw9807",
        "flash": False,
        "camera_id": "/base/soc@0/cci@ac50000/i2c-bus@0/camera@2d",
        "node": "libcamera_input._base_soc_0_cci_ac50000_i2c-bus_0_camera_2d",
        "label_es": "Frontal 10MP",
        "label_en": "Front 10MP",
        "modes": [
            (3648, 2736, "10 MP (4:3)"),
            (3648, 2052, "FHD+ (16:9)"),
            (1920, 1080, "FHD (16:9)"),
        ],
    },
]

STRINGS = {
    "es": {
        "title": "Cámara Pro V60",
        "photo": "Foto",
        "video": "Video",
        "stop": "Detener",
        "pro": "PRO",
        "flash_off": "Flash: No",
        "flash_torch": "Linterna",
        "flash_auto": "Flash: Sí",
        "mic_std": "Mic: Normal",
        "mic_asmr": "Mic: ASMR Estéreo",
        "focus": "Enfoque VCM",
        "fixed_focus": "Foco fijo",
        "macro": "Macro",
        "mid": "Medio",
        "inf": "Infinito",
        "gain": "Ganancia (ISO)",
        "exposure": "Exposición",
        "reset": "Auto / Restablecer",
        "ready": "Listo",
        "capturing": "Capturando fotografía...",
        "saved_photo": "Foto guardada: {name}",
        "saved_video": "Video guardado: {name}",
        "recording": "REC {t}",
        "err_preview": "Error de vista previa",
        "err_capture": "No se pudo capturar: {err}",
        "rot_90": "90°",
        "rot_180": "180°",
        "rot_270": "270°",
        "rot_0": "0°",
    },
    "en": {
        "title": "V60 Pro Camera",
        "photo": "Photo",
        "video": "Video",
        "stop": "Stop",
        "pro": "PRO",
        "flash_off": "Flash: Off",
        "flash_torch": "Torch",
        "flash_auto": "Flash: On",
        "mic_std": "Mic: Normal",
        "mic_asmr": "Mic: ASMR Stereo",
        "focus": "VCM Focus",
        "fixed_focus": "Fixed focus",
        "macro": "Macro",
        "mid": "Mid",
        "inf": "Infinity",
        "gain": "Analogue Gain",
        "exposure": "Exposure",
        "reset": "Auto / Reset",
        "ready": "Ready",
        "capturing": "Capturing photo...",
        "saved_photo": "Saved photo: {name}",
        "saved_video": "Saved video: {name}",
        "recording": "REC {t}",
        "err_preview": "Preview error",
        "err_capture": "Capture failed: {err}",
        "rot_90": "90°",
        "rot_180": "180°",
        "rot_270": "270°",
        "rot_0": "0°",
    },
}

ROTATIONS = [
    ("90r", "rot_90"),
    ("180", "rot_180"),
    ("90l", "rot_270"),
    ("identity", "rot_0"),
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
    """Parse min/max/default for exposure and analogue_gain from v4l2-ctl."""
    bounds = {
        "exposure": (4, 3000, 1000),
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


def capture_still_jpeg(
    camera_id: str, width: int, height: int, out_path: str,
    settle_frames: int = 8, video_dir: str = "90l"
) -> None:
    """Capture one settled JPEG frame at native sensor resolution via libcamerasrc."""
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    desc = (
        f'libcamerasrc camera-name="{camera_id}" ! '
        f"video/x-raw,width={width},height={height} ! "
        f"videoconvert ! videoflip video-direction={video_dir} ! "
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
    try:
        for idx in range(settle_frames + 10):
            sample = sink.emit("try-pull-sample", 3 * Gst.SECOND)
            if sample is None:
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
    codec: str = "h264",
):
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    if headless:
        preview_branch = "fakesink sync=false"
    else:
        preview_branch = "videoconvert ! gtk4paintablesink name=sink"
    enc_chain = "v4l2h265enc ! h265parse" if codec == "h265" else "v4l2h264enc ! h264parse"
    desc = (
        f'libcamerasrc camera-name="{camera_id}" ! '
        f"video/x-raw,width={width},height={height} ! tee name=t "
        f"t. ! queue leaky=downstream max-size-buffers=2 ! "
        f"videoconvert ! videoflip video-direction={video_dir} ! {preview_branch} "
        f"t. ! queue max-size-buffers=8 ! videoconvert ! videorate ! "
        f"video/x-raw,format=NV12,framerate=30/1 ! "
        f"{enc_chain} ! queue ! mux. "
        f"pulsesrc ! audioconvert ! audioresample ! avenc_aac ! queue ! mux. "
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


class V60CameraApp(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.lgv60.ProCamera")
        self.subdevs = discover_subdevs()
        self.cam_idx = 0
        self.mode_idx = 0
        self.flash_mode = 0  # 0=off, 1=torch, 2=flash-on-capture
        self.rot_idx = 2     # default 90° counter-clockwise (90l) for upright portrait
        self.vres_idx = 1    # default 1080p Venus HW encode (720p / 1080p / 4K)
        self.codec_idx = 0   # default H.264 (H.264 / HEVC Venus HW)
        self.asmr_mic = False
        self.recording = False
        self.rec_start = 0.0
        self.rec_path = ""
        self.rec_timer_id = None
        self.preview_pipe = None
        self.record_pipe = None
        self.pro_visible = False
        self.grid_visible = False
        self.settings_visible = False
        self.capture_mode = "photo"  # "video", "photo", "pro"
        self.last_rear_idx = 0
        self._busy = False
        self._suppress_ctrl = False
        self._toast_timer_id = None

        self.win = None
        self.picture = None
        self.grid_area = None
        self.rec_badge = None
        self.lens_pill = None
        self.settings_box = None
        self.status_lbl = None
        self.cam_buttons = {}
        self.mode_tab_btns = {}
        self.mode_dropdown = None
        self.pro_box = None
        self.focus_scale = None
        self.focus_row = None
        self.gain_scale = None
        self.exp_scale = None
        self.flash_btn = None
        self.vres_btn = None
        self.codec_btn = None
        self.mic_btn = None
        self.photo_btn = None
        self.video_btn = None
        self.shutter_btn = None
        self.flip_btn = None
        self.gallery_btn = None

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
        self.win.set_default_size(420, 780)
        self.win.connect("close-request", self._on_close)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.win.set_child(root)

        # 1. Single ultra-clean pure-black top bar
        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        top_bar.add_css_class("cam-topbar")
        top_bar.set_homogeneous(True)

        self.flash_btn = Gtk.Button(label="⚡")
        self.flash_btn.add_css_class("icon-btn")
        self.flash_btn.set_tooltip_text(t("flash_off"))
        self.flash_btn.connect("clicked", self._on_flash_cycle)
        top_bar.append(self.flash_btn)

        grid_btn = Gtk.ToggleButton(label="3×3")
        grid_btn.add_css_class("icon-btn")
        grid_btn.connect("toggled", self._on_grid_toggled)
        top_bar.append(grid_btn)

        self.mode_dropdown = Gtk.DropDown()
        self.mode_dropdown.add_css_class("res-pill")
        self.mode_dropdown.connect("notify::selected", self._on_mode_changed)
        top_bar.append(self.mode_dropdown)

        gear_btn = Gtk.ToggleButton(label="⚙")
        gear_btn.add_css_class("icon-btn")
        gear_btn.connect("toggled", self._on_settings_toggled)
        top_bar.append(gear_btn)
        root.append(top_bar)

        # Collapsible Settings strip (Video resolution / Venus codec / Mic)
        self.settings_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.settings_box.add_css_class("settings-drawer")
        self.settings_box.set_homogeneous(True)
        self.settings_box.set_visible(False)

        self.vres_btn = Gtk.Button(label=VIDEO_RES_OPTS[self.vres_idx][2])
        self.vres_btn.add_css_class("chip-btn")
        self.vres_btn.connect("clicked", self._on_vres_cycle)
        self.settings_box.append(self.vres_btn)

        self.codec_btn = Gtk.Button(label=VIDEO_CODECS[self.codec_idx][1])
        self.codec_btn.add_css_class("chip-btn")
        self.codec_btn.connect("clicked", self._on_codec_cycle)
        self.settings_box.append(self.codec_btn)

        self.mic_btn = Gtk.Button(label=t("mic_std"))
        self.mic_btn.add_css_class("chip-btn")
        self.mic_btn.connect("clicked", self._on_mic_toggle)
        self.settings_box.append(self.mic_btn)
        root.append(self.settings_box)

        # 2. Full-bleed edge-to-edge viewfinder with overlays
        vf_overlay = Gtk.Overlay()
        vf_overlay.set_vexpand(True)
        vf_overlay.set_hexpand(True)

        self.picture = Gtk.Picture()
        self.picture.set_content_fit(Gtk.ContentFit.CONTAIN)
        self.picture.set_vexpand(True)
        self.picture.set_hexpand(True)
        self.picture.add_css_class("viewfinder")
        vf_overlay.set_child(self.picture)

        self.grid_area = Gtk.DrawingArea()
        self.grid_area.set_can_target(False)
        self.grid_area.set_visible(False)
        self.grid_area.set_draw_func(self._draw_grid, None)
        vf_overlay.add_overlay(self.grid_area)

        self.rec_badge = Gtk.Label(label="")
        self.rec_badge.add_css_class("rec-badge")
        self.rec_badge.set_halign(Gtk.Align.CENTER)
        self.rec_badge.set_valign(Gtk.Align.START)
        self.rec_badge.set_margin_top(12)
        self.rec_badge.set_visible(False)
        self.rec_badge.set_can_target(False)
        vf_overlay.add_overlay(self.rec_badge)

        # Floating bottom lens pill (0.5x | 1x) right over the viewfinder
        self.lens_pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        self.lens_pill.add_css_class("lens-pill")
        self.lens_pill.set_halign(Gtk.Align.CENTER)
        self.lens_pill.set_valign(Gtk.Align.END)
        self.lens_pill.set_margin_bottom(14)
        for idx, lbl in ((1, "0.5x"), (0, "1x")):
            btn = Gtk.ToggleButton(label=lbl)
            btn.add_css_class("lens-btn")
            btn.set_active(idx == self.cam_idx)
            btn.connect("clicked", lambda b, i=idx: self._on_camera_selected(i, b))
            self.lens_pill.append(btn)
            self.cam_buttons[idx] = btn
        vf_overlay.add_overlay(self.lens_pill)

        self.status_lbl = Gtk.Label(label=t("ready"))
        self.status_lbl.add_css_class("status-toast")
        self.status_lbl.set_halign(Gtk.Align.CENTER)
        self.status_lbl.set_valign(Gtk.Align.START)
        self.status_lbl.set_margin_top(12)
        self.status_lbl.set_visible(False)
        self.status_lbl.set_can_target(False)
        vf_overlay.add_overlay(self.status_lbl)

        root.append(vf_overlay)

        # Collapsible PRO manual controls drawer
        self.pro_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        self.pro_box.add_css_class("pro-drawer")
        self.pro_box.set_visible(False)

        self.focus_row = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        f_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        f_lbl = Gtk.Label(label=t("focus"), xalign=0)
        f_lbl.set_hexpand(True)
        f_hdr.append(f_lbl)
        for preset_key, preset_val in (("macro", 850), ("mid", 450), ("inf", 150)):
            b = Gtk.Button(label=t(preset_key))
            b.connect("clicked", lambda _btn, v=preset_val: self._set_focus_preset(v))
            f_hdr.append(b)
        self.focus_row.append(f_hdr)

        self.focus_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 1023, 1)
        self.focus_scale.set_draw_value(True)
        self.focus_scale.connect("value-changed", self._on_focus_changed)
        self.focus_row.append(self.focus_scale)
        self.pro_box.append(self.focus_row)

        g_lbl = Gtk.Label(label=t("gain"), xalign=0)
        self.pro_box.append(g_lbl)
        self.gain_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 1, 16, 1)
        self.gain_scale.set_draw_value(True)
        self.gain_scale.connect("value-changed", self._on_gain_changed)
        self.pro_box.append(self.gain_scale)

        e_lbl = Gtk.Label(label=t("exposure"), xalign=0)
        self.pro_box.append(e_lbl)
        self.exp_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 4, 3000, 10)
        self.exp_scale.set_draw_value(True)
        self.exp_scale.connect("value-changed", self._on_exp_changed)
        self.pro_box.append(self.exp_scale)

        rst_btn = Gtk.Button(label=t("reset"))
        rst_btn.connect("clicked", self._on_pro_reset)
        self.pro_box.append(rst_btn)
        root.append(self.pro_box)

        # 3. Mode carousel row (Video · PHOTO · Manual Pro)
        mode_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=18)
        mode_row.add_css_class("mode-row")
        mode_row.set_halign(Gtk.Align.CENTER)
        mode_defs = [
            ("video", "Video"),
            ("photo", "FOTO" if detect_lang() == "es" else "PHOTO"),
            ("pro", "Manual Pro"),
        ]
        for mk, mlbl in mode_defs:
            mb = Gtk.Button(label=mlbl)
            mb.add_css_class("mode-tab")
            if mk == self.capture_mode:
                mb.add_css_class("mode-tab-active")
            mb.connect("clicked", lambda _b, k=mk: self._set_capture_mode(k))
            mode_row.append(mb)
            self.mode_tab_btns[mk] = mb
        root.append(mode_row)

        # 4. Classic flagship bottom shutter bar: Gallery | Big Circle Shutter | Flip
        shutter_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        shutter_row.add_css_class("shutter-bar")
        shutter_row.set_homogeneous(True)

        gal_box = Gtk.Box(halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER)
        self.gallery_btn = Gtk.Button(label="▣")
        self.gallery_btn.add_css_class("gallery-btn")
        self.gallery_btn.connect("clicked", self._on_open_gallery)
        gal_box.append(self.gallery_btn)
        shutter_row.append(gal_box)

        shut_box = Gtk.Box(halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER)
        self.shutter_btn = Gtk.Button(label="")
        self.shutter_btn.add_css_class("shutter-circle")
        self.shutter_btn.set_size_request(70, 70)
        self.shutter_btn.connect("clicked", self._on_primary_shutter)
        shut_box.append(self.shutter_btn)
        shutter_row.append(shut_box)

        flip_box = Gtk.Box(halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER)
        self.flip_btn = Gtk.Button(label="↻")
        self.flip_btn.add_css_class("flip-btn")
        self.flip_btn.connect("clicked", self._on_flip_camera)
        flip_box.append(self.flip_btn)
        shutter_row.append(flip_box)

        # Hidden aliases so existing photo/video enable/disable code keeps working
        self.photo_btn = self.shutter_btn
        self.video_btn = self.shutter_btn
        root.append(shutter_row)

        self._sync_camera_controls()
        self.win.present()
        GLib.timeout_add(250, self._start_preview)

    def _apply_css(self):
        css = b"""
        window { background-color: #000000; color: #f5f5f5; }
        .cam-topbar { background-color: #000000; padding: 8px 10px; }
        .icon-btn { background: transparent; border: none; color: #ffffff; font-size: 15px; font-weight: 600; min-height: 36px; border-radius: 18px; }
        .icon-btn:checked { color: #f59e0b; background-color: rgba(255,255,255,0.12); }
        .flash-torch { color: #f59e0b; }
        .flash-auto { color: #60a5fa; }
        .res-pill { background-color: #1f1f1f; color: #ffffff; border: 1px solid #3a3a3a; border-radius: 8px; padding: 0 6px; font-size: 11px; font-weight: bold; }
        .settings-drawer { background-color: #0d0d0d; padding: 6px 10px; }
        .viewfinder { background-color: #000000; }
        .lens-pill { background-color: rgba(0,0,0,0.52); border-radius: 20px; padding: 3px 6px; }
        .lens-btn { background: transparent; border: none; color: rgba(255,255,255,0.75); font-size: 12px; font-weight: 600; min-width: 40px; min-height: 28px; border-radius: 14px; }
        .lens-btn:checked { background-color: rgba(255,255,255,0.25); color: #ffffff; }
        .chip-btn { background-color: #1e1e1e; color: #ffffff; border-radius: 10px; padding: 4px 8px; font-size: 12px; }
        .rec-badge { background-color: rgba(217,48,37,0.92); color: #ffffff; border-radius: 12px; padding: 3px 12px; font-weight: bold; font-size: 12px; }
        .status-toast { background-color: rgba(0,0,0,0.65); color: #ffffff; border-radius: 10px; padding: 4px 12px; font-size: 12px; }
        .pro-drawer { background-color: #0d0d0d; border-top: 1px solid #1f1f1f; padding: 8px 12px; }
        .mode-row { background-color: #000000; padding: 10px 0 6px 0; }
        .mode-tab { background: transparent; border: none; color: rgba(255,255,255,0.6); font-size: 13px; font-weight: 500; }
        .mode-tab-active { color: #ffffff; font-weight: bold; border-bottom: 2px solid #f59e0b; border-radius: 0; }
        .shutter-bar { background-color: #000000; padding: 10px 18px 20px 18px; }
        .gallery-btn { background-color: #1f1f1f; color: #d8dee9; border: 1px solid #3a3a3a; border-radius: 10px; min-width: 46px; min-height: 46px; font-size: 18px; }
        .flip-btn { background-color: #1f1f1f; color: #ffffff; border: 1px solid #3a3a3a; border-radius: 23px; min-width: 46px; min-height: 46px; font-size: 20px; }
        .shutter-circle { background-color: #ffffff; border: 4px solid #000000; outline: 2px solid #ffffff; border-radius: 35px; min-width: 70px; min-height: 70px; }
        .shutter-video { background-color: #ef4444; border: 4px solid #000000; outline: 2px solid #ffffff; border-radius: 35px; min-width: 70px; min-height: 70px; }
        .shutter-recording { background-color: #ef4444; border: 4px solid #000000; outline: 2px solid #ffffff; border-radius: 14px; min-width: 58px; min-height: 58px; }
        """
        prov = Gtk.CssProvider()
        prov.load_from_data(css)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def _show_status(self, msg: str, duration_ms: int = 2600):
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

    def _sync_camera_controls(self):
        cam = self.current_cam()
        self._suppress_ctrl = True
        try:
            labels = Gtk.StringList.new([m[2] for m in cam["modes"]])
            self.mode_dropdown.set_model(labels)
            self.mode_idx = min(self.mode_idx, len(cam["modes"]) - 1)
            self.mode_dropdown.set_selected(self.mode_idx)

            self.flash_btn.set_sensitive(bool(cam["flash"]))
            if not cam["flash"] and self.flash_mode != 0:
                self.flash_mode = 0
                self.flash_btn.set_label("⚡")
                self.flash_btn.remove_css_class("flash-torch")
                self.flash_btn.remove_css_class("flash-auto")
                self.flash_btn.set_tooltip_text(t("flash_off"))
                set_flash_brightness(0)

            sdev = self.subdevs.get(cam["sensor"])
            bounds = read_ctrl_bounds(sdev)
            emin, emax, edef = bounds["exposure"]
            self.exp_scale.set_range(emin, emax)
            self.exp_scale.set_value(edef)
            gmin, gmax, gdef = bounds["analogue_gain"]
            self.gain_scale.set_range(gmin, gmax)
            self.gain_scale.set_value(gdef)

            vcm_dev = self.subdevs.get(cam["vcm"]) if cam["vcm"] else None
            self.focus_row.set_visible(bool(vcm_dev))
            if vcm_dev:
                self.focus_scale.set_value(0)
        finally:
            self._suppress_ctrl = False

    def _stop_preview(self):
        if self.preview_pipe is not None:
            pipe = self.preview_pipe
            self.preview_pipe = None
            try:
                pipe.set_state(Gst.State.NULL)
                pipe.get_state(1 * Gst.SECOND)
            except Exception:
                pass

    def _start_preview(self):
        if self.recording or self._busy:
            return False
        self._stop_preview()
        cam = self.current_cam()
        video_dir = ROTATIONS[self.rot_idx][0]
        desc = (
            f'libcamerasrc camera-name="{cam["camera_id"]}" ! '
            f"video/x-raw,width=1280,height=720 ! videoconvert ! "
            f"videoflip video-direction={video_dir} ! videoconvert ! "
            f"gtk4paintablesink name=sink"
        )
        try:
            pipe = Gst.parse_launch(desc)
            sink = pipe.get_by_name("sink")
            if sink is not None:
                paintable = sink.get_property("paintable")
                self.picture.set_paintable(paintable)
            self.preview_pipe = pipe
            self.status_lbl.set_label(t("ready"))

            def _async_play(p=pipe):
                ret = p.set_state(Gst.State.PLAYING)
                if ret == Gst.StateChangeReturn.FAILURE:
                    p.set_state(Gst.State.NULL)
                    GLib.idle_add(self.status_lbl.set_label, t("err_preview"))

            threading.Thread(target=_async_play, daemon=True).start()
        except Exception as exc:
            self.status_lbl.set_label(f"{t('err_preview')}: {exc}")
        return False

    def _on_camera_selected(self, idx: int, btn):
        if self.recording or self._busy:
            if btn is not None:
                btn.set_active(idx == self.cam_idx)
            return
        for i, b in self.cam_buttons.items():
            b.set_active(i == idx)
        if idx == self.cam_idx:
            return
        self.cam_idx = idx
        self.mode_idx = 0
        self._sync_camera_controls()
        self._start_preview()

    def _on_mode_changed(self, dropdown, _pspec):
        if self._suppress_ctrl:
            return
        self.mode_idx = int(dropdown.get_selected())

    def _on_pro_toggled(self, btn):
        self.pro_visible = btn.get_active()
        self.pro_box.set_visible(self.pro_visible)

    def _on_settings_toggled(self, btn):
        self.settings_visible = btn.get_active()
        self.settings_box.set_visible(self.settings_visible)

    def _set_capture_mode(self, mode):
        if self.recording:
            return
        self.capture_mode = mode
        for k, b in self.mode_tab_btns.items():
            if k == mode:
                b.add_css_class("mode-tab-active")
            else:
                b.remove_css_class("mode-tab-active")
        self.pro_visible = (mode == "pro")
        self.pro_box.set_visible(self.pro_visible)
        self.shutter_btn.remove_css_class("shutter-circle")
        self.shutter_btn.remove_css_class("shutter-video")
        self.shutter_btn.remove_css_class("shutter-recording")
        self.shutter_btn.add_css_class("shutter-video" if mode == "video" else "shutter-circle")

    def _on_primary_shutter(self, _btn):
        if self.capture_mode == "video" or self.recording:
            self._on_toggle_video(_btn)
        else:
            self._on_take_photo(_btn)

    def _on_flip_camera(self, _btn):
        if self.recording or self._busy:
            return
        if self.cam_idx == 2:
            self._on_camera_selected(self.last_rear_idx, None)
            self.lens_pill.set_visible(True)
        else:
            self.last_rear_idx = self.cam_idx
            self._on_camera_selected(2, None)
            self.lens_pill.set_visible(False)

    def _on_grid_toggled(self, btn):
        self.grid_visible = btn.get_active()
        self.grid_area.set_visible(self.grid_visible)
        if self.grid_visible:
            self.grid_area.queue_draw()

    def _draw_grid(self, _area, cr, width, height, _data):
        cr.set_source_rgba(1.0, 1.0, 1.0, 0.35)
        cr.set_line_width(1.0)
        for i in (1, 2):
            x = width * i / 3.0
            y = height * i / 3.0
            cr.move_to(x, 0)
            cr.line_to(x, height)
            cr.move_to(0, y)
            cr.line_to(width, y)
        cr.stroke()

    def _on_open_gallery(self, _btn):
        pic_dir = os.path.expanduser("~/Pictures/V60-Camera")
        os.makedirs(pic_dir, exist_ok=True)
        try:
            subprocess.Popen(["xdg-open", pic_dir])
        except Exception as exc:
            self.status_lbl.set_label(str(exc))

    def _on_vres_cycle(self, _btn):
        self.vres_idx = (self.vres_idx + 1) % len(VIDEO_RES_OPTS)
        self.vres_btn.set_label(VIDEO_RES_OPTS[self.vres_idx][2])

    def _on_codec_cycle(self, _btn):
        self.codec_idx = (self.codec_idx + 1) % len(VIDEO_CODECS)
        self.codec_btn.set_label(VIDEO_CODECS[self.codec_idx][1])

    def _on_flash_cycle(self, _btn):
        if not self.current_cam()["flash"]:
            return
        self.flash_mode = (self.flash_mode + 1) % 3
        self.flash_btn.remove_css_class("flash-torch")
        self.flash_btn.remove_css_class("flash-auto")
        if self.flash_mode == 0:
            self.flash_btn.set_label("⚡")
            self.flash_btn.set_tooltip_text(t("flash_off"))
            set_flash_brightness(0)
            self._show_status(t("flash_off"), 1400)
        elif self.flash_mode == 1:
            self.flash_btn.set_label("⚡")
            self.flash_btn.add_css_class("flash-torch")
            self.flash_btn.set_tooltip_text(t("flash_torch"))
            set_flash_brightness(90)
            self._show_status(t("flash_torch"), 1400)
        else:
            self.flash_btn.set_label("⚡A")
            self.flash_btn.add_css_class("flash-auto")
            self.flash_btn.set_tooltip_text(t("flash_auto"))
            set_flash_brightness(0)
            self._show_status(t("flash_auto"), 1400)

    def _on_rot_cycle(self, _btn):
        if self.recording or self._busy:
            return
        self.rot_idx = (self.rot_idx + 1) % len(ROTATIONS)
        self.rot_btn.set_label(t(ROTATIONS[self.rot_idx][1]))
        self._start_preview()

    def _on_mic_toggle(self, _btn):
        self.asmr_mic = not self.asmr_mic
        switch_pipewire_mic(self.asmr_mic)
        self.mic_btn.set_label(t("mic_asmr") if self.asmr_mic else t("mic_std"))

    def _set_focus_preset(self, val: int):
        self.focus_scale.set_value(val)

    def _on_focus_changed(self, scale):
        if self._suppress_ctrl:
            return
        vcm_key = self.current_cam()["vcm"]
        vcm_dev = self.subdevs.get(vcm_key) if vcm_key else None
        if vcm_dev:
            set_v4l2_ctrl(vcm_dev, "focus_absolute", int(scale.get_value()))

    def _on_gain_changed(self, scale):
        if self._suppress_ctrl:
            return
        sdev = self.subdevs.get(self.current_cam()["sensor"])
        if sdev:
            set_v4l2_ctrl(sdev, "analogue_gain", int(scale.get_value()))

    def _on_exp_changed(self, scale):
        if self._suppress_ctrl:
            return
        sdev = self.subdevs.get(self.current_cam()["sensor"])
        if sdev:
            set_v4l2_ctrl(sdev, "exposure", int(scale.get_value()))

    def _on_pro_reset(self, _btn):
        self._sync_camera_controls()
        cam = self.current_cam()
        sdev = self.subdevs.get(cam["sensor"])
        bounds = read_ctrl_bounds(sdev)
        if sdev:
            set_v4l2_ctrl(sdev, "analogue_gain", bounds["analogue_gain"][2])
            set_v4l2_ctrl(sdev, "exposure", bounds["exposure"][2])
        vcm_dev = self.subdevs.get(cam["vcm"]) if cam["vcm"] else None
        if vcm_dev:
            set_v4l2_ctrl(vcm_dev, "focus_absolute", 0)

    def _on_take_photo(self, _btn):
        if self._busy or self.recording:
            return
        self._busy = True
        self.photo_btn.set_sensitive(False)
        self._show_status(t("capturing"), 0)
        cam = self.current_cam()
        w, h, _ = self.current_mode()
        use_flash = cam["flash"] and self.flash_mode == 2
        restore_torch = 90 if (cam["flash"] and self.flash_mode == 1) else 0

        stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
        out_dir = os.path.expanduser("~/Pictures/V60-Camera")
        out_path = os.path.join(out_dir, f"IMG_{stamp}.jpg")

        self._stop_preview()

        video_dir = ROTATIONS[self.rot_idx][0]
        def worker():
            err = None
            try:
                if use_flash:
                    set_flash_brightness(255)
                last_exc = None
                for attempt in range(10):
                    time.sleep(0.25 if attempt == 0 else 0.25)
                    try:
                        capture_still_jpeg(cam["camera_id"], w, h, out_path, settle_frames=8, video_dir=video_dir)
                        last_exc = None
                        break
                    except Exception as exc:
                        last_exc = exc
                        # Retry while wireplumber finishes releasing /dev/media0
                        msg = str(exc).lower()
                        if attempt < 9 and ("busy" in msg or "failed to start" in msg or "timeout" in msg or "no camera" in msg or "pipeline" in msg):
                            continue
                        raise
                if last_exc is not None:
                    raise last_exc
            except Exception as exc:
                err = str(exc)
            finally:
                if use_flash:
                    set_flash_brightness(restore_torch)
                GLib.idle_add(self._on_photo_done, out_path, err)

        threading.Thread(target=worker, daemon=True).start()

    def _on_photo_done(self, out_path: str, err):
        self._busy = False
        self.photo_btn.set_sensitive(True)
        self._start_preview()
        if err:
            self._show_status(t("err_capture", err=err), 4000)
        else:
            self._show_status(t("saved_photo", name=os.path.basename(out_path)), 2600)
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
        out_dir = os.path.expanduser("~/Videos/V60-Camera")
        self.rec_path = os.path.join(out_dir, f"VID_{stamp}.mp4")

        self._stop_preview()
        time.sleep(0.15)
        try:
            vw, vh, _ = VIDEO_RES_OPTS[self.vres_idx]
            codec_id = VIDEO_CODECS[self.codec_idx][0]
            pipe = build_video_record_pipeline(
                cam["camera_id"],
                self.rec_path,
                headless=False,
                video_dir=ROTATIONS[self.rot_idx][0],
                width=vw,
                height=vh,
                codec=codec_id,
            )
            sink = pipe.get_by_name("sink")
            if sink is not None:
                self.picture.set_paintable(sink.get_property("paintable"))
            ret = pipe.set_state(Gst.State.PLAYING)
            if ret == Gst.StateChangeReturn.FAILURE:
                pipe.set_state(Gst.State.NULL)
                self.status_lbl.set_label(t("err_preview"))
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
            self.rec_badge.set_label(f"● REC 00:00 · {VIDEO_RES_OPTS[self.vres_idx][2]} {VIDEO_CODECS[self.codec_idx][1]}")
            self.rec_badge.set_visible(True)
            self.rec_timer_id = GLib.timeout_add(500, self._tick_rec_timer)
        except Exception as exc:
            self._show_status(t("err_capture", err=exc), 4000)
            self._start_preview()

    def _tick_rec_timer(self):
        if not self.recording:
            return False
        sec = int(time.monotonic() - self.rec_start)
        mmss = f"{sec // 60:02d}:{sec % 60:02d}"
        dot = "●" if int(time.monotonic() * 2) % 2 == 0 else "○"
        self.rec_badge.set_label(f"{dot} REC {mmss} · {VIDEO_RES_OPTS[self.vres_idx][2]} {VIDEO_CODECS[self.codec_idx][1]}")
        self.status_lbl.set_label(t("recording", t=mmss))
        return True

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
        self._show_status(t("saved_video", name=os.path.basename(self.rec_path)), 3000)

    def _on_close(self, _win):
        if self.recording:
            self._stop_recording()
        self._stop_preview()
        set_flash_brightness(0)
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
        jw, jh = 0, 0
        pos = 2
        while pos + 9 < jsize:
            if jdata[pos] != 0xff:
                break
            marker = jdata[pos + 1]
            if marker in (0xc0, 0xc1, 0xc2):
                jh = int.from_bytes(jdata[pos + 5:pos + 7], "big")
                jw = int.from_bytes(jdata[pos + 7:pos + 9], "big")
                break
            seg_len = int.from_bytes(jdata[pos + 2:pos + 4], "big")
            pos += 2 + seg_len
        print(f"Photo JPEG OK: {jsize} bytes, dims={jw}x{jh}, header={hdr.hex()}")
        if jsize < 10240 or hdr[:2] != b"\xff\xd8" or (jw, jh) != (3468, 4616):
            print("FAIL: invalid JPEG or dims")
            return 1

        # Reject dead-black or constant-color frames by decoding raw RGB samples
        dec_pipe = Gst.parse_launch(
            f'filesrc location="{jpg_path}" ! jpegdec ! videoconvert ! '
            f"videoscale ! video/x-raw,format=RGB,width=160,height=120 ! "
            f"appsink name=dsink emit-signals=false max-buffers=1 drop=true"
        )
        dsink = dec_pipe.get_by_name("dsink")
        dec_pipe.set_state(Gst.State.PLAYING)
        try:
            dsample = dsink.emit("try-pull-sample", 5 * Gst.SECOND)
            if dsample is None:
                print("FAIL: could not decode captured JPEG for pixel variance check")
                return 1
            dbuf = dsample.get_buffer()
            dok, dmap = dbuf.map(Gst.MapFlags.READ)
            if not dok:
                print("FAIL: could not map decoded JPEG buffer")
                return 1
            rgb = bytes(dmap.data)
            dbuf.unmap(dmap)
        finally:
            dec_pipe.set_state(Gst.State.NULL)
        import math
        mn = min(rgb)
        mx = max(rgb)
        mean = sum(rgb) / len(rgb)
        std = math.sqrt(sum((v - mean) ** 2 for v in rgb) / len(rgb))
        print(f"Photo pixel stats: min={mn} max={mx} mean={mean:.2f} std={std:.2f}")
        if (mx - mn) <= 10 or std <= 1.0:
            print("FAIL: captured JPEG is flat/dead-black")
            return 1

        mp4_path = os.path.join(tmp, "test.mp4")
        pipe = build_video_record_pipeline(CAMERAS[0]["camera_id"], mp4_path, headless=True, video_dir="90l")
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
