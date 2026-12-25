#!/bin/bash
set -euo pipefail
variant=${1:-f2a}
case $variant in f2a|f2b) ;; *) exit 2 ;; esac
cd "$(dirname "$0")/../.kernel-build/$variant"
release=$(cat include/config/kernel.release)
[[ $release == 6.18.63-g949ac8dac477-$variant ]]
dtb=arch/arm/boot/dts/rockchip/rk3128-pomera-dm250.dtb
image=arch/arm/boot/zImage
scripts/dtc/dtc -q -I dtb -O dts "$dtb" > dm250-check.dts
grep -F 'compatible = "kingjim,pomera-dm250", "rockchip,rk3128";' dm250-check.dts
grep -F 'compatible = "rockchip,rk3128-pmu", "syscon", "simple-mfd";' dm250-check.dts
for key in SUSPEND PM_SLEEP ARM_CPU_SUSPEND ARCH_ROCKCHIP MODULES; do
    grep -Fx "CONFIG_$key=y" .config
done
python3 - "$release" "$image" <<'PY'
from pathlib import Path
import sys
release, image = sys.argv[1:]
def check(ok, name):
    if not ok:
        raise SystemExit(f"Check failed: {name}")
check(Path(image).read_bytes()[36:40] == bytes.fromhex("18286f01"), image)
with open("vmlinux", "rb") as f:
    header = f.read(20)
check(header[:6] == b"\x7fELF\x01\x01" and header[18:20] == b"\x28\0", "ARM ELF32")
modules = Path("modules.order").read_text().splitlines()
check(modules, "modules.order")
names = {Path(name).stem for name in modules}
for required in ("brcmfmac", "hci_uart", "tun"):
    check(required in names, required)
for name in modules:
    ko = Path(name).with_suffix(".ko")
    check(b"vermagic=" + release.encode() + b" " in ko.read_bytes(), ko)
print(f"{release}: {len(modules)} modules")
PY
if [[ $variant == f2b ]]; then
    python3 ../../kernel/f2b/verify.py
else
    ! grep -q 'pomera,wfi-sram' dm250-check.dts || exit 1
fi
sha256sum "$image" "$dtb" .config
