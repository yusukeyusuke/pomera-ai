#!/usr/bin/python3 -I
"""Read-only snapshots of the RK3128 DDR controller on a Japanese DM250."""
import mmap
import sys
from pathlib import Path

PCTL = 0x20004000
MCFG1 = 0x7C
STAT = 0x08


def describe(config, status):
    idle = config & 255
    state = status & 7
    trigger = (status >> 4) & 7
    name = {1: "config", 3: "access", 5: "low-power"}.get(state, "other")
    return (f"MCFG1={config:#010x} SR_IDLE={idle} "
            f"STAT={status:#010x} state={state}({name}) lp_trig={trigger}")


def read_pair():
    board = Path("/proc/device-tree/compatible").read_bytes().split(b"\0")
    if (sys.byteorder != "little" or b"kingjim,pomera-dm250" not in board or
            b"rockchip,rk3128" not in board):
        raise SystemExit("Expected DM250 / RK3128")
    with open("/dev/mem", "rb", buffering=0) as mem:
        with mmap.mmap(mem.fileno(), 4096, access=mmap.ACCESS_READ, offset=PCTL) as page:
            with memoryview(page).cast("I") as words:
                if words.itemsize != 4:
                    raise SystemExit("Expected 32-bit MMIO reads")
                return words[MCFG1 // 4], words[STAT // 4]


if __name__ == "__main__":
    if len(sys.argv) == 1:
        try:
            pair = read_pair()
        except OSError as error:
            raise SystemExit(f"Cannot read DM250 registers: {error}") from None
    elif len(sys.argv) == 3:
        pair = tuple(int(x, 16) for x in sys.argv[1:])
        if not all(0 <= x <= 0xffffffff for x in pair):
            raise SystemExit("Expected two 32-bit hex values")
    else:
        raise SystemExit("usage: ddr-status.py [MCFG1_hex STAT_hex]")
    print(describe(*pair))
