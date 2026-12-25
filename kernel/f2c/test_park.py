"""Execute the actual linked ARM code on four emulated CPUs with shared SRAM."""
import itertools
import os
from pathlib import Path
import subprocess
import tempfile

from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UC_PROT_READ, UC_PROT_EXEC
from unicorn.arm_const import (UC_ARM_REG_PC, UC_ARM_REG_LR, UC_ARM_REG_R0,
                              UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_SP)

ROOT = Path(__file__).resolve().parents[2] / ".kernel-build"
MODULE = ROOT / "f2c/pomera_park.ko"
PREFIX = os.environ.get("CROSS_COMPILE", "arm-linux-gnueabihf-")
BASE = 0x10080000
CODE, BOX, END = BASE + 4096, BASE + 16, BASE + 8192 - 4


def linked():
    symbols = subprocess.check_output([PREFIX + "nm", MODULE], text=True)
    addr = {a[2]: int(a[0], 16) for line in symbols.splitlines()
            if len(a := line.split()) == 3 and a[2].startswith("rendezvous_")}
    a, b = addr["rendezvous_start"], addr["rendezvous_end"]
    assert a % 8 == 0 and 0 < b - a < 4092
    with tempfile.TemporaryDirectory() as d:
        path = Path(d) / "code"
        subprocess.run([PREFIX + "objcopy", "-O", "binary", "-j", ".text",
                        MODULE, path], check=True)
        data = path.read_bytes()[a:b]
    assert len(data) == b - a
    return data


def trial(order, code, budget=96):
    u = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    u.mem_map(BASE, 8192)
    u.mem_write(CODE, code)
    u.mem_protect(CODE, 4096, UC_PROT_READ | UC_PROT_EXEC)
    cores = {}
    for cpu in order:
        for reg, value in [(UC_ARM_REG_PC, CODE), (UC_ARM_REG_LR, END),
                           (UC_ARM_REG_R0, BOX), (UC_ARM_REG_R1, cpu),
                           (UC_ARM_REG_R2, budget), (UC_ARM_REG_SP, 0)]:
            u.reg_write(reg, value)
        cores[cpu] = u.context_save()
    results = {}
    for tick in range(512):
        for cpu in order:
            if cpu in results:
                continue
            u.context_restore(cores[cpu])
            u.emu_start(u.reg_read(UC_ARM_REG_PC), END, count=1 + (tick + cpu) % 7)
            if u.reg_read(UC_ARM_REG_PC) == END:
                results[cpu] = u.reg_read(UC_ARM_REG_R0)
                assert u.reg_read(UC_ARM_REG_SP) == 0
            cores[cpu] = u.context_save()
        if len(results) == len(order):
            break
    assert len(results) == len(order)
    assert not any(u.mem_read(BASE, 16)) and not any(u.mem_read(BOX + 16, 4064))
    return results, u.mem_read(BOX, 16)


code = linked()
for order in itertools.permutations(range(4)):
    result, box = trial(order, code)
    assert not any(result.values()) and box == bytes.fromhex("01000000" + "02000000"*3)
for missing in range(4):
    result, _ = trial([i for i in range(4) if i != missing], code)
    assert all(result.values())
print(f"{len(code)} bytes: 24 start orders and 4 missing-core cases passed")
