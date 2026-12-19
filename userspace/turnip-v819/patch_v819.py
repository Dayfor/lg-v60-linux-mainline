#!/usr/bin/env python3
import pathlib
import re

# 1. Limitar rondas de optimizacion NIR en ir3_nir.c (evita stuttering al compilar shaders)
nir_path = pathlib.Path("src/freedreno/ir3/ir3_nir.c")
if nir_path.exists():
    txt = nir_path.read_text()
    old_loop = "   bool did_progress = false;\n   do {"
    new_loop = "   bool did_progress = false;\n   int opt_round = 0;\n   do {"
    old_while = "   } while (progress);"
    new_while = "   } while (progress && ++opt_round < 3);"
    if old_loop in txt and old_while in txt and "opt_round" not in txt:
        txt = txt.replace(old_loop, new_loop, 1).replace(old_while, new_while, 1)
        nir_path.write_text(txt)
        print("[OK] ir3_nir.c -> Rondas NIR limitadas a 3")

# 2. Ampliar max_descriptor_set_size en tu_device.cc para DXVK 2.x / VKD3D
dev_path = pathlib.Path("src/freedreno/vulkan/tu_device.cc")
if dev_path.exists():
    txt = dev_path.read_text()
    old_desc = "static const size_t max_descriptor_set_size = MAX_SET_SIZE / (4 * FDL6_TEX_CONST_DWORDS);"
    new_desc = "static const size_t max_descriptor_set_size = 1048576;"
    assert old_desc in txt, "No se encontro max_descriptor_set_size en tu_device.cc"
    txt = txt.replace(old_desc, new_desc, 1)
    dev_path.write_text(txt)
    print("[OK] tu_device.cc -> max_descriptor_set_size = 1048576")

# 3. Propiedades hardware Adreno 650 (solo bloque a6xx_gen3, manteniendo instr_cache_size=127 estable)
hw_path = pathlib.Path("src/freedreno/common/freedreno_devices.py")
if hw_path.exists():
    txt = hw_path.read_text()
    m = re.search(r"(a6xx_gen3\s*=\s*GPUProps\(.*?\n\s*\))", txt, flags=re.DOTALL)
    assert m, "No se encontro bloque a6xx_gen3 en freedreno_devices.py"
    block = m.group(1)
    block = block.replace("has_8bpp_ubwc = False,", "has_8bpp_ubwc = True,")
    block = block.replace("lrz_track_quirk = True,", "lrz_track_quirk = False,")
    block = block.replace("round_robin_errata = False,", "round_robin_errata = True,")
    txt = txt[:m.start(1)] + block + txt[m.end(1):]
    hw_path.write_text(txt)
    print("[OK] freedreno_devices.py -> Perfil hardware A650 (solo a6xx_gen3) aplicado")
