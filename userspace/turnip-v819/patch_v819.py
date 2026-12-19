#!/usr/bin/env python3
import pathlib
import re

# 1. Compilador ir3: 3 rondas de optimizacion (compilacion rapida sin stuttering)
ir3_path = pathlib.Path("src/freedreno/ir3/ir3_compiler.c")
if ir3_path.exists():
    txt = ir3_path.read_text()
    txt = re.sub(r"#define\s+MAX_OPT_ROUNDS\s+\d+", "#define MAX_OPT_ROUNDS 3", txt)
    ir3_path.write_text(txt)
    print("[OK] ir3_compiler.c -> MAX_OPT_ROUNDS = 3")

# 2. Limites de descriptores dinamicos para DXVK 2.x / VKD3D
dev_path = pathlib.Path("src/freedreno/vulkan/tu_device.cc")
if dev_path.exists():
    txt = dev_path.read_text()
    for field in [
        "maxDescriptorSetUpdateAfterBindUniformBuffers",
        "maxDescriptorSetUpdateAfterBindStorageBuffers",
        "maxDescriptorSetUpdateAfterBindSampledImages",
    ]:
        txt = re.sub(rf"({field}\s*=\s*)\d+;", r"\g<1>1048576;", txt)
    dev_path.write_text(txt)
    print("[OK] tu_device.cc -> Descriptores ampliados (1M)")

# 3. Hardware Adreno 650 (a6xx_gen3) estilo Qualcomm v819
hw_path = pathlib.Path("src/freedreno/common/freedreno_devices.py")
if hw_path.exists():
    txt = hw_path.read_text()
    replacements = [
        (r"has_8bpp_ubwc\s*=\s*False,", "has_8bpp_ubwc = True,"),
        (r"lrz_track_quirk\s*=\s*True,", "lrz_track_quirk = False,"),
        (r"instr_cache_size\s*=\s*127,", "instr_cache_size = 128,"),
        (r"round_robin_errata\s*=\s*False,", "round_robin_errata = True,"),
    ]
    for pattern, repl in replacements:
        txt = re.sub(
            rf"(a6xx_gen3\s*=\s*GPUProps\(.*?){pattern}",
            rf"\1{repl}",
            txt,
            count=1,
            flags=re.DOTALL,
        )
    hw_path.write_text(txt)
    print("[OK] freedreno_devices.py -> Perfil hardware A650 (a6xx_gen3) aplicado")
