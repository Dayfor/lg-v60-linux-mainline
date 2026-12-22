#!/usr/bin/env python3
import pathlib
import re

# 1. Ampliar max_descriptor_set_size en tu_device.cc para DXVK 2.x / VKD3D
dev_path = pathlib.Path("src/freedreno/vulkan/tu_device.cc")
if dev_path.exists():
    txt = dev_path.read_text()
    old_desc = "static const size_t max_descriptor_set_size = MAX_SET_SIZE / (4 * FDL6_TEX_CONST_DWORDS);"
    new_desc = "static const size_t max_descriptor_set_size = 1048576;"
    assert old_desc in txt, "No se encontro max_descriptor_set_size en tu_device.cc"
    txt = txt.replace(old_desc, new_desc, 1)
    dev_path.write_text(txt)
    print("[OK] tu_device.cc -> max_descriptor_set_size = 1048576")

# 2. Propiedades hardware Adreno 650 (solo bloque a6xx_gen3, manteniendo instr_cache_size=127 estable)
hw_path = pathlib.Path("src/freedreno/common/freedreno_devices.py")
if hw_path.exists():
    txt = hw_path.read_text()
    m = re.search(r"(a6xx_gen3\s*=\s*GPUProps\(.*?\n\s*\))", txt, flags=re.DOTALL)
    assert m, "No se encontro bloque a6xx_gen3 en freedreno_devices.py"
    block = m.group(1)
    orig_block = block
    for old_s, new_s in (
        ("has_8bpp_ubwc = False,", "has_8bpp_ubwc = True,"),
        ("lrz_track_quirk = True,", "lrz_track_quirk = False,"),
        ("round_robin_errata = False,", "round_robin_errata = True,"),
    ):
        if old_s in block:
            block = block.replace(old_s, new_s)
        elif new_s not in block:
            print(f"[WARN] freedreno_devices.py: no se encontró '{old_s}' en a6xx_gen3")
    assert block != orig_block or "has_8bpp_ubwc = True," in block, "Ningún cambio aplicado en freedreno_devices.py"
    txt = txt[:m.start(1)] + block + txt[m.end(1):]
    hw_path.write_text(txt)
    print("[OK] freedreno_devices.py -> Perfil hardware A650 (solo a6xx_gen3) aplicado")

# 3. Inyectar perfil global v819 en 00-turnip-defaults.conf (icache, 5 descriptor sets, FSR2 UMA, UBO OOB)
driconf_path = pathlib.Path("src/freedreno/vulkan/00-turnip-defaults.conf")
if driconf_path.exists():
    txt = driconf_path.read_text()
    target = '<device driver="turnip">'
    v819_block = '''<device driver="turnip">
        <!-- Perfil global Adreno 650 v819 (LG V60 Mainline) -->
        <application name="Turnip v819 Global Profile" executable=".*">
            <option name="tu_independent_icache_miss" value="true" />
            <option name="tu_dont_reserve_descriptor_set" value="true" />
            <option name="tu_allow_oob_indirect_ubo_loads" value="true" />
            <option name="tu_expose_device_local_only_memory_type" value="true" />
            <option name="tu_enable_fast_border_color_for_undefined_formats" value="true" />
            <option name="tu_use_tex_coord_round_nearest_even_mode" value="true" />
        </application>'''
    assert target in txt, "No se encontro <device driver=\"turnip\"> en 00-turnip-defaults.conf"
    if "Turnip v819 Global Profile" not in txt:
        txt = txt.replace(target, v819_block, 1)
        driconf_path.write_text(txt)
        print("[OK] 00-turnip-defaults.conf -> Perfil global v819 (icache, 5 desc sets, FSR2, UBO OOB) aplicado")
