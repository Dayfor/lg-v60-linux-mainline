# Advanced Camera Stack, ToF & Hardware Video Codecs (`[FUERTE-08]`)

> **Status:** Main, ultrawide, and front cameras + Venus hardware decoder/encoder active on Linux `7.2.0`. Rear ToF (`irs2381c`) and closed-loop OIS remain work in progress.
> **Tested on:** LG V60 ThinQ 5G (`LM-V600TM`, slot `_b`), Linux `7.2.0` (`#106`), Mobian Plasma Mobile 6.

---

## Verified Hardware Map (Stock DTS vs. Mainline Live)

| Component | Stock (`kona-timelm-camera_revb.dtsi`) | Specs (Optics) | Mainline Live (`7.2.0`) | Status |
|---|---|---|---|---|
| **Rear Main (64 MP)** | `qcom,cam-sensor` on `cam_cci0` (`s5kgw1`) | `9248×6936`, `1/1.72"`, `0.8 µm` (`1.6 µm` 4-in-1), `f/1.8`, `26–27 mm`, `78°`, Dual Pixel PDAF, OIS+EIS | `s5kgw1 21-003d` (`v4l-subdev24`) | Working |
| **Rear Main VCM / AF** | `qcom,actuator0` (`cam_vaf` 3.0 V) | AF actuator | `lc898217xc 21-0072` (`v4l-subdev25`) | Working |
| **Rear Main OIS** | `qcom,ois0` (`cam_vaf` + `cam_v_custom1` 3.0 V) | Optical stabilization | `s5kgw1_ois_fw.h` present in repo | Partial / WIP |
| **Rear Ultrawide (13 MP)** | `qcom,cam-sensor` (`eeprom_wide`) | `4160×3120`, `1/3.4"`, `1.00 µm`, `f/1.9`, `12 mm`, `117°`, Fixed Focus | `s5k3m5 22-0010` (`v4l-subdev29`) | Working |
| **Front Selfie (10 MP)** | `qcom,cam-sensor` (`actuator_vt`) | `3648×2736`, `1/3.1"`, `1.22 µm`, `f/1.9`, `30 mm`, `72.5°` | `s5k3j1 23-002d` (`v4l-subdev27`) | Working |
| **Front VCM / AF** | `qcom,actuator1` | AF actuator | `dw9807 23-000c` (`v4l-subdev28`, runtime PM fixed) | Working |
| **Rear Flash** | `qcom,camera-flash` | LED flash | `white:flash` (`v4l-subdev26`) | Working |
| **Rear ToF 3D / Z-Cam** | **`irs2381c`** (Infineon REAL3 / pmd, `cci1` master `1`, `0x7a`→`0x3d`, `csiphy3`, `mclk3` 19.2 MHz, `tlmm 97`/`109`) | `0.3 MP` (`240×160` HQVGA), `1/4"`, `14 µm`, `f/1.4`, `80°`, IR depth | `24-003d` + 3 regulators live (`v60_irs2381c.ko` probe) | Bringing up |
| **HW Video Decoder** | Qualcomm Venus | Up to `8192×8192` (`H264`/`VP80`/`HEVC`) | `qcom-venus-decoder` (`/dev/video14`) | **Working** |
| **HW Video Encoder** | Qualcomm Venus | Up to `8192×8192` (`NV12`/`Q08C`) | `qcom-venus-encoder` (`/dev/video15`) | **Working** |

> **Verified live Venus HW encode + decode (`7.2.0 #107`, GStreamer V4L2):**
> - `v4l2h264enc` + `v4l2h264dec` (`1080p` & **`4K 3840×2160@30`**): **`PASS`**
> - `v4l2h265enc` + `v4l2h265dec` (**`4K 3840×2160@30`**): **`PASS`**
> - All four GStreamer plugins (`v4l2h264enc`, `v4l2h265enc`, `v4l2h264dec`, `v4l2h265dec`) present and verified.

> **Audit correction:** The rear Time-of-Flight sensor in stock `kona-timelm-camera_revb.dtsi` is **`irs2381c`** (`0x7a`, `cam_cci1`, Infineon REAL3), not `IMX518`. All three stock regulators are now live on `boot-v60-110.img`: `vreg_cam_rear_w_io` (`1800000 uV`, `tlmm 98`), `vreg_cam_tof_vdd` (`3300000 uV`, `pm8150b_gpios 10`), and `vreg_cam_tof_illu_vdd` (`3600000 uV`, `pm8150l_gpios 1`).

---

## Remaining Work
1. **ToF (`irs2381c`):** add `cam_cci1` (`0x7a`) DTS node, three fixed GPIO regulators (`3.3 V`, `3.6 V`, `1.8 V`), and a V4L2 subdev driver / `pmd` calibration loader.
2. **Closed-loop OIS:** complete firmware/gyro stabilization hookup on `s5kgw1` / `lc898217xc`.
3. **4K/60 fps & 3A tuning:** tune `libcamera` SoftISP/GPUISP pipelines and verify `v4l2h264enc`/`v4l2h265enc` throughput via `/dev/video14` and `/dev/video15`.
