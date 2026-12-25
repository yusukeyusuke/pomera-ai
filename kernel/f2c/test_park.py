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


PCTL, PMU = 0x20004000, 0x100a0000


class Controller(Peripheral):
    def __init__(self, mode):
        super().__init__(mode)
        self.state = 3
        self.count = 0
        self.commands = []
        self.probe = False
        self.cfg = int(mode == "enabled")
        self.changes = []

    def setup(self, u):
        u.mem_write(BOX + 60, struct.pack("<I", self.probe))
        u.mem_write(BOX + 32, struct.pack("<II", PCTL, PMU))
        u.mmio_map(PMU, 4096, self.domains, None, self.forbidden, None)
        u.mmio_map(PCTL, 4096, self.status_read, None, self.command, None)

    def domains(self, u, offset, size, _):
        assert offset == 8 and size == 4
        return 6 if self.mode == "vio" else 14

    def forbidden(self, *args):
        raise AssertionError("unexpected PMU write")

    def status_read(self, u, offset, size, _):
        assert offset in (8, 124) and size == 4
        if offset == 124:
            return self.cfg
        if self.mode == "wrong":
            return 5
        if self.count:
            self.count -= 1
            if not self.count:
                self.state = {2: 1, 4: 3}[self.state]
        return self.state

    def command(self, u, offset, size, value, _):
        assert offset in (4, 124) and size == 4 and self.control == 0x1085
        assert struct.unpack("<4I", u.mem_read(BOX, 16)) == (16, 4, 4, 4)
        assert self.status == READY
        if offset == 124:
            assert self.probe and self.state == 1 and self.commands == [1]
            assert value == int(not self.changes)
            if len(self.changes) < 4:
                self.changes.append(value)
            if self.mode == "nochange" or (not value and
                    (self.mode == "sticky" or (self.mode == "retryzero" and len(self.changes) == 2))):
                return
            self.cfg = value
            return
        assert self.cfg == 0
        self.commands.append(value)
        if value == 1:
            assert self.state == 3
            if self.mode != "ignored":
                self.state = 2
                self.count = 4100 if self.mode == "latecfg" else 3
        else:
            assert value == 2 and self.state == 1
            if self.mode == "never" or (self.mode == "repeat" and len(self.commands) == 2):
                return
            self.state = 4
            self.count = 4100 if self.mode == "latego" else 3

    def write(self, u, offset, size, value, _):
        assert size == 4 and offset == 0x148 and self.state == 3
        if not self.writes:
            return super().write(u, offset, size, value, None)
        self.writes.append(value)
        if value in (0x10001, 0x10000):
            assert struct.unpack("<4I", u.mem_read(BOX, 16)) == (16, 4, 4, 4)
            if self.mode != "guard":
                self.control = 0x1084 | (value & 1)
        else:
            assert value == 0x10000000 and self.control == 0x1084
            self.control, self.status = 0x84, 0


def trial(order, code, budget=96, device=None):
    u = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    u.mem_map(BASE, 8192)
    u.mem_write(CODE, code)
    u.mem_protect(CODE, 4096, UC_PROT_READ | UC_PROT_EXEC)
    if device:
        u.mmio_map(GRF, 4096, device.read, None, device.write, None)
    ddr = isinstance(device, Controller)
    if ddr:
        device.setup(u)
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
    if ddr and device.mode in ("never", "sticky"):
        assert not results and device.state == 1 and device.status == READY
        assert struct.unpack("<4I", u.mem_read(BOX, 16)) == (16, 4, 4, 4)
        return
    assert len(results) == len(order)
    if ddr:
        assert not any(u.mem_read(BASE, 16)) and not any(u.mem_read(BOX + 64, 4016))
        assert device.state == 3 and device.control == 0x84 and device.status == 0
        return results, struct.unpack("<16I", u.mem_read(BOX, 64))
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
for order in itertools.permutations(range(4)):
    dev = Controller("ok")
    result, box = trial(order, code, device=dev)
    assert dev.commands == [1, 2] and not any(result.values())
    assert box[:8] == (1, 2, 2, 2, 0x1084, READY, 0x84, 0)
    assert box[10:15] == (3, 1, 3, 0, 0)
for mode, leader, commands in [
        ("vio", 9, []), ("enabled", 9, []), ("wrong", 9, []),
        ("guard", 11, []), ("ignored", 12, [1]), ("latecfg", 12, [1, 2]),
        ("latego", 12, [1, 2]), ("repeat", 12, [1, 2, 2])]:
    dev = Controller(mode)
    result, box = trial(range(4), code, device=dev)
    assert box[0] == leader and all(result.values()) and dev.commands == commands, mode
trial(range(4), code, device=Controller("never"))
print("DDR: 24 orders, 8 rejection/recovery cases and permanent stall passed")

for order in itertools.permutations(range(4)):
    dev = Controller("ok")
    dev.probe = True
    result, box = trial(order, code, device=dev)
    assert not any(result.values()) and dev.changes == [1, 0]
    assert dev.commands == [1, 2] and box[10:] == (3, 1, 3, 0, 0, 2)
for mode, changes, state in [
        ("vio", [], 1), ("enabled", [], 1), ("wrong", [], 1),
        ("guard", [], 0), ("latecfg", [], 1), ("ignored", [], 1),
        ("nochange", [1, 0], 3), ("retryzero", [1, 0, 0], 3),
        ("latego", [1, 0], 2), ("repeat", [1, 0], 2)]:
    dev = Controller(mode)
    dev.probe = True
    result, box = trial(range(4), code, device=dev)
    assert dev.changes == changes and box[15] == state, (mode, box)
    assert box[0] != 1 or state == 3
dev = Controller("sticky")
dev.probe = True
trial(range(4), code, device=dev)
assert dev.commands == [1] and dev.cfg == 1
print("SR_IDLE: 24 orders, 10 fault cases and permanent restore failure passed")
