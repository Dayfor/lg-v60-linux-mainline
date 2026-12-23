#!/usr/bin/env bash
set -euo pipefail

# 1. Exportar variables globales de DXVK-Sarek, DX11 y Turnip Adreno 650 en armada-steam
if [ -f /usr/local/bin/armada-steam ]; then
    sudo python3 - << 'PY'
p = "/usr/local/bin/armada-steam"
txt = open(p).read()
vars_to_add = [
    "export PROTON_DXVK_SAREK=1",
    "export PROTON_NO_D3D12=1",
    "export MESA_SHADER_CACHE_DIR=\"$HOME/.cache/mesa_shader_cache\"",
]
for line in vars_to_add:
    if line not in txt:
        txt = txt.replace("export PROTON_ENABLE_WAYLAND=0", "export PROTON_ENABLE_WAYLAND=0\n" + line, 1)
txt = txt.replace(
    "export DXVK_CONFIG=\"dxvk.numCompilerThreads=2\"",
    "export DXVK_CONFIG=\"dxvk.numCompilerThreads=1\""
)
open(p, "w").write(txt)
PY
fi

mkdir -p "$HOME/.cache/mesa_shader_cache"

# 2. Asignar proton-cachyos-11.0-arm64 como herramienta global y para todos los juegos instalados
python3 - << 'PY'
import glob, os, re

cfg = os.path.expanduser("~/.local/share/Steam/config/config.vdf")
if not os.path.exists(cfg):
    raise SystemExit(0)

appids = []
for p in glob.glob("/media/sd-linux/SteamLibrary/steamapps/appmanifest_*.acf") + glob.glob(os.path.expanduser("~/.local/share/Steam/steamapps/appmanifest_*.acf")):
    m = re.search(r"appmanifest_(\d+)\.acf$", p)
    if m and m.group(1) not in {"4185400", "4427310", "4628740", "1628350", "1391110", "228980"}:
        appids.append(m.group(1))

entries = ["""\t\t\t\t\t"0"
\t\t\t\t\t{
\t\t\t\t\t\t"name"\t\t"proton-cachyos-11.0-arm64"
\t\t\t\t\t\t"config"\t\t""
\t\t\t\t\t\t"priority"\t\t"75"
\t\t\t\t\t}"""]

for aid in sorted(set(appids)):
    entries.append(f"""\t\t\t\t\t"{aid}"
\t\t\t\t\t{{
\t\t\t\t\t\t"name"\t\t"proton-cachyos-11.0-arm64"
\t\t\t\t\t\t"config"\t\t""
\t\t\t\t\t\t"priority"\t\t"250"
\t\t\t\t\t}}""")

new_block = "\"CompatToolMapping\"\n\t\t\t\t{\n" + "\n".join(entries) + "\n\t\t\t\t}"
txt = open(cfg, encoding="utf-8", errors="replace").read()
txt2 = re.sub(r"\"CompatToolMapping\"\s*\{.*?\n\t\t\t\t\}", new_block, txt, count=1, flags=re.S)
open(cfg, "w", encoding="utf-8").write(txt2)
PY
