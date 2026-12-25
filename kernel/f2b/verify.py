"""Check the final linked ARM code and DTB from .kernel-build/f2b."""
from pathlib import Path
import re


def require(value, name):
    if not value:
        raise SystemExit(f"F2-B verification failed: {name}")
    return value


def check_tree(dts):
    def block(name, parent):
        match = require(re.search(r"^(\t+)" + re.escape(name) +
                                  r" \{(.*?)^\1\};", parent, re.M | re.S), name)
        return match[2]

    sram = block("sram@10080000", dts)
    require("ranges = <0x00 0x10080000 0x2000>;" in sram, "8 KiB SRAM")
    require("reg = <0x00 0x10>;" in block("smp-sram@0", sram), "SMP mailbox")
    code = block("sram-section@1000", sram)
    require("reg = <0x1000 0x1000>;" in code, "second page")
    require('label = "pomera-wfi";' in code and "protect-exec;" in code,
            "executable pool")
    ref = require(re.search(r"pomera,wfi-sram = <(0x[0-9a-f]+)>;", dts), "reference")
    require(f"phandle = <{ref[1]}>;" in code, "phandle")


def check_image():
    symbols = {}
    for line in Path("System.map").read_text().splitlines():
        addr, _, name, *_ = line.split()
        if name in {"_text", "pomera_wfi_start", "pomera_wfi_end", "pomera_idle"}:
            symbols[name] = int(addr, 16)
    require(len(symbols) == 4, "linked symbols")
    image = Path("arch/arm/boot/Image").read_bytes()
    start = symbols["pomera_wfi_start"] - symbols["_text"]
    end = symbols["pomera_wfi_end"] - symbols["_text"]
    require(start > 0 and start % 8 == 0, "fncpy alignment")
    # ARM little-endian: dsb sy, wfi, bx lr.
    require(image[start:end] == bytes.fromhex("4ff07ff5 03f020e3 1eff2fe1"), "WFI code")
    for param in ("enabled", "returns"):
        require(f"pomera_sram.{param}".encode() + b"\0" in image, param)


if __name__ == "__main__":
    check_tree(Path("dm250-check.dts").read_text())
    config = Path(".config").read_text().splitlines()
    for opt in ("SRAM", "SRAM_EXEC", "SYSFS", "ARCH_HAS_SET_MEMORY"):
        require(f"CONFIG_{opt}=y" in config, opt)
    check_image()
    print("F2-B: protected second page, linked 12-byte ARM routine and parameters OK")
