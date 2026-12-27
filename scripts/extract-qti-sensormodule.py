#!/usr/bin/env python3
"""Extract modes, power settings and I2C register tables from QTI Chromatix V2.0.0 sensormodule binaries.

Usage:
  ./extract-qti-sensormodule.py /path/to/com.qti.sensormodule.s5kgw1.bin --summary
  ./extract-qti-sensormodule.py /path/to/com.qti.sensormodule.s5kgw1.bin --mode 1 --c-array s5kgw1_mode_7680x4320_regs
  ./extract-qti-sensormodule.py /path/to/com.qti.sensormodule.irs2381c_4e.bin --power
"""

import argparse
import struct
import sys


def load_chromatix(path: str):
    data = open(path, "rb").read()
    if not data.startswith(b"QTI Chromatix Header"):
        raise ValueError(f"{path}: not a QTI Chromatix Header binary")
    entries = []
    idx = 0
    while True:
        off = 0xf0 + idx * 0x48
        if off + 0x48 > len(data):
            break
        raw = data[off : off + 0x48]
        name = raw[:32].split(b"\x00", 1)[0]
        if not name or not all(32 <= b < 127 for b in name):
            break
        t, parent, doff, dsz, eid = struct.unpack_from("<5Q", raw, 32)
        entries.append((idx, name.decode(), t, parent, doff, dsz, eid))
        idx += 1

    # Compute exact data section base using first sensorName entry
    sn_entries = [e for e in entries if e[1] == "sensorName"]
    if not sn_entries:
        raise ValueError("No sensorName entry found")
    base_guess = 0xf0 + len(entries) * 0x48
    # Search near base_guess for first printable lowercase sensor name
    base = base_guess
    for off in range(max(0, base_guess - 0x200), min(len(data), base_guess + 0x200), 4):
        s = data[off + sn_entries[0][4] : off + sn_entries[0][4] + sn_entries[0][5]].split(b"\x00", 1)[0]
        if 3 <= len(s) <= 16 and all(97 <= b <= 122 or 48 <= b <= 57 or b == 95 for b in s):
            base = off
            break
    return data, entries, base


def extract_mode_regs(data, entries, base, mode_idx: int):
    reg_entries = [e for e in entries if e[1] == "regSetting"]
    reg_e = reg_entries[mode_idx]
    chunk = data[base + reg_e[4] : base + reg_e[4] + reg_e[5]]
    n = len(chunk) // 80
    out = []
    for i in range(n):
        fields = struct.unpack_from("<10Q", chunk, i * 80)
        val_child = entries[fields[4] - 2]
        val = struct.unpack_from("<I", data, base + val_child[4])[0]
        out.append((fields[2], val))
    return out


def cmd_summary(data, entries, base):
    sn = [e for e in entries if e[1] == "sensorName"][0]
    name = data[base + sn[4] : base + sn[4] + sn[5]].split(b"\x00", 1)[0].decode()
    sc_entries = [e for e in entries if e[1] == "streamConfiguration"]
    res_e = [e for e in entries if e[1] == "resolutionData"][0]
    print(f"Sensor: {name} | entries={len(entries)} | base=0x{base:x} | streamConfigs={len(sc_entries)}")
    if not sc_entries:
        return
    stride = res_e[5] // len(sc_entries)
    res_chunk = data[base + res_e[4] : base + res_e[4] + res_e[5]]
    for m, sc in enumerate(sc_entries):
        s = res_chunk[m * stride : (m + 1) * stride]
        hts = struct.unpack_from("<I", s, 0x18)[0]
        vts = struct.unpack_from("<I", s, 0x20)[0]
        rate = struct.unpack_from("<Q", s, 0x38)[0]
        c = data[base + sc[4] : base + sc[4] + sc[5]]
        w = struct.unpack_from("<I", c, 0x20)[0]
        h = struct.unpack_from("<I", c, 0x28)[0]
        fps = (rate / (hts * vts)) if (hts and vts and rate) else 0.0
        print(f"  M[{m:2d}] {w:4d}x{h:<4d}  hts={hts:<6d} vts={vts:<5d} rate={rate:<11d} max_fps={fps:5.1f}")


def cmd_power(data, entries, base):
    pwr_entries = [e for e in entries if e[1] == "powerSetting"]
    for i, pe in enumerate(pwr_entries[:4]):
        chunk = data[base + pe[4] : base + pe[4] + pe[5]]
        vals = struct.unpack_from(f"<{len(chunk)//4}I", chunk, 0)
        print(f"powerSetting[{i}] (sz={pe[5]} bytes):")
        for g in range(0, len(vals), 4):
            print(f"  +{g*4:02x}: {vals[g:g+4]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bin_path")
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--power", action="store_true")
    ap.add_argument("--mode", type=int)
    ap.add_argument("--c-array", default="")
    args = ap.parse_args()

    data, entries, base = load_chromatix(args.bin_path)
    if args.summary:
        cmd_summary(data, entries, base)
    if args.power:
        cmd_power(data, entries, base)
    if args.mode is not None:
        regs = extract_mode_regs(data, entries, base, args.mode)
        if args.c_array:
            print(f"static const struct cci_reg_sequence {args.c_array}[] = {{")
            for r, v in regs:
                print(f"\t{{ CCI_REG16(0x{r:04x}), 0x{v:04x} }},")
            print("};")
        else:
            for r, v in regs:
                print(f"0x{r:04x} = 0x{v:04x}")


if __name__ == "__main__":
    main()
