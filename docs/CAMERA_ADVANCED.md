# Advanced Camera Stack, ToF & Hardware Video Codecs (`[FUERTE-08]`)

> **Status:** Main, ultrawide, and front cameras + Venus hardware decoder/encoder active on Linux `7.2.0`. Rear ToF (`irs2381c`) and closed-loop OIS remain work in progress.
> **Tested on:** LG V60 ThinQ 5G (`LM-V600TM`, slot `_b`), Linux `7.2.0` (`#106`), Mobian Plasma Mobile 6.

---

## Verified Hardware Map (Stock DTS vs. Mainline Live)

| Component | Stock (`kona-timelm-camera_revb.dtsi`) | Mainline Live (`7.2.0`) | Status |
|---|---|---|---|
| **Rear Main (64 MP)** | `qcom,cam-sensor` on `cam_cci0` (`s5kgw1`) | `s5kgw1 21-003d` (`v4l-subdev24`) | Working |
| **Rear Main VCM / AF** | `qcom,actuator0` (`cam_vaf` 3.0 V) | `lc898217xc 21-0072` (`v4l-subdev25`) | Working |
| **Rear Main OIS** | `qcom,ois0` (`cam_vaf` + `cam_v_custom1` 3.0 V) | `s5kgw1_ois_fw.h` present in repo | Partial / WIP |
| **Rear Ultrawide (13 MP)** | `qcom,cam-sensor` (`eeprom_wide`) | `s5k3m5 22-0010` (`v4l-subdev29`) | Working |
| **Front Selfie (10 MP)** | `qcom,cam-sensor` (`actuator_vt`) | `s5k3j1 23-002d` (`v4l-subdev27`) | Working |
| **Front VCM / AF** | `qcom,actuator1` | `dw9807 23-000c` (`v4l-subdev28`, runtime PM fixed) | Working |
| **Rear Flash** | `qcom,camera-flash` | `white:flash` (`v4l-subdev26`) | Working |
| **Rear ToF (Depth)** | **`irs2381c`** (Infineon REAL3 / pmd, `cci1` master `1`, addr `0x7a`, `csiphy3`, `mclk3` 19.2 MHz, `tlmm 97`/`109`, `camera_tof_vdd_ldo` 3.3 V, `camera_tof_illu_vdd_ldo` 3.6 V, `camera_rear_wide_tof_io_ldo` 1.8 V) | Not yet enabled | WIP |
| **HW Video Decoder** | Qualcomm Venus | `qcom-venus-decoder` (`/dev/video14`, `H264`/`VP80`/`HEVC`, up to `8192×8192`) | **Working** |
| **HW Video Encoder** | Qualcomm Venus | `qcom-venus-encoder` (`/dev/video15`, `NV12`/`Q08C`, up to `8192×8192`) | **Working** |

> **Verified live Venus HW encode + decode (`7.2.0 #107`, GStreamer V4L2):**
> - `v4l2h264enc` + `v4l2h264dec` (`1080p` & **`4K 3840×2160@30`**): **`PASS`**
> - `v4l2h265enc` + `v4l2h265dec` (**`4K 3840×2160@30`**): **`PASS`**
> - All four GStreamer plugins (`v4l2h264enc`, `v4l2h265enc`, `v4l2h264dec`, `v4l2h265dec`) present and verified.

> **Audit correction:** The rear Time-of-Flight sensor in stock `kona-timelm-camera_revb.dtsi` is **`irs2381c`** (`0x7a`, `cam_cci1`, Infineon REAL3), not `IMX518`. Note: the 1.8 V IO regulator (`vreg_cam_rear_w_io`, `tlmm 98`) is already present in `sm8250-lge-timelm.dts`; only `camera_tof_vdd_ldo` (`3.3 V`, `pm8150b_gpios 10`, `vin-supply = <&vreg_bob>`) and `camera_tof_illu_vdd_ldo` (`3.6 V`, `pm8150l_gpios 1`) remain to be added.

---

## Remaining Work
1. **ToF (`irs2381c`):** add `cam_cci1` (`0x7a`) DTS node, three fixed GPIO regulators (`3.3 V`, `3.6 V`, `1.8 V`), and a V4L2 subdev driver / `pmd` calibration loader.
2. **Closed-loop OIS:** complete firmware/gyro stabilization hookup on `s5kgw1` / `lc898217xc`.
3. **4K/60 fps & 3A tuning:** tune `libcamera` SoftISP/GPUISP pipelines and verify `v4l2h264enc`/`v4l2h265enc` throughput via `/dev/video14` and `/dev/video15`.
