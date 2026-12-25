"""Execute the actual linked ARM code on four emulated CPUs with shared SRAM."""
import itertools
import os
import struct
from pathlib import Path
import subprocess
import tempfile

from unicorn import Uc, UC_ARCH_ARM, UC_MODE_ARM, UC_PROT_READ, UC_PROT_EXEC
from unicorn.arm_const import (UC_ARM_REG_PC, UC_ARM_REG_LR, UC_ARM_REG_R0,
                              UC_ARM_REG_R1, UC_ARM_REG_R2, UC_ARM_REG_R3, UC_ARM_REG_SP)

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


GRF = 0x20008000
READY = 0x808000


class Peripheral:
    def __init__(self, mode):
        self.mode = mode
        self.control = 0x1084 if mode == "busy" else 0x84
        self.status = READY if mode == "stale" else 0
        self.writes = []

    def read(self, u, offset, size, _):
        assert size == 4 and offset in (0x148, 0x14c)
        return self.control if offset == 0x148 else self.status

    def write(self, u, offset, size, value, _):
        assert size == 4 and offset == 0x148
        assert struct.unpack("<4I", u.mem_read(BOX, 16)) == (0, 1, 1, 1)
        self.writes.append(value)
        if len(self.writes) == 1:
            assert value == 0x10001000
            if self.mode != "noecho":
                self.control = 0x1084
            self.status = {"idle": 1 << 23, "ack": 1 << 15,
                           "timeout": 0}.get(self.mode, READY)
        else:
            assert value == 0x10000000
            if self.mode == "retry" and len(self.writes) == 2:
                return
            self.control = 0x84
            if self.mode != "stuck":
                self.status = 0


def trial(order, code, budget=96, device=None):
    u = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    u.mem_map(BASE, 8192)
    u.mem_write(CODE, code)
    u.mem_protect(CODE, 4096, UC_PROT_READ | UC_PROT_EXEC)
    if device:
        u.mmio_map(GRF, 4096, device.read, None, device.write, None)
    cores = {}
    for cpu in order:
        for reg, value in [(UC_ARM_REG_PC, CODE), (UC_ARM_REG_LR, END),
                           (UC_ARM_REG_R0, BOX), (UC_ARM_REG_R1, cpu),
                           (UC_ARM_REG_R3, GRF if device else 0),
                           (UC_ARM_REG_R2, 524288 if cpu and device else budget), (UC_ARM_REG_SP, 0)]:
            u.reg_write(reg, value)
        cores[cpu] = u.context_save()
    results = {}
    for tick in range(4096):
        for cpu in order:
            if cpu in results:
                continue
            u.context_restore(cores[cpu])
            u.emu_start(u.reg_read(UC_ARM_REG_PC), END, count=1024 if tick > 48 else 1 + (tick + cpu) % 7)
            if u.reg_read(UC_ARM_REG_PC) == END:
                results[cpu] = u.reg_read(UC_ARM_REG_R0)
                assert u.reg_read(UC_ARM_REG_SP) == 0
            cores[cpu] = u.context_save()
        if len(results) == len(order):
            break
    assert len(results) == len(order)
    if device:
        assert not any(u.mem_read(BASE, 16)) and not any(u.mem_read(BOX + 32, 4048))
        return results, struct.unpack("<8I", u.mem_read(BOX, 32))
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
for order in itertools.permutations(range(4)):
    dev = Peripheral("ok")
    result, box = trial(order, code, device=dev)
    assert not any(result.values()) and box == (1, 2, 2, 2, 0x1084, READY, 0x84, 0)
    assert len(dev.writes) == 2
for missing in range(4):
    dev = Peripheral("ok")
    result, _ = trial([i for i in range(4) if i != missing], code, device=dev)
    assert all(result.values()) and not dev.writes
for mode, leader, writes in [("busy", 4, 0), ("stale", 4, 0), ("noecho", 5, 2),
                             ("idle", 6, 2), ("ack", 6, 2), ("timeout", 6, 2),
                             ("retry", 1, 3), ("stuck", 7, 3)]:
    dev = Peripheral(mode)
    result, box = trial(range(4), code, device=dev)
    assert box[0] == leader and len(dev.writes) == writes, (mode, box)
    assert all(result.values()) if leader != 1 else not any(result.values())
    if writes:
        assert dev.control == 0x84 and dev.status == (READY if mode == "stuck" else 0)
print("Combined: 24 orders, 4 missing-core and 8 peripheral cases passed")
