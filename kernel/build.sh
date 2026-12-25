#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD/.kernel-build
rev=949ac8dac477f27f4ce4c8b85981f7296f12f64b
src=$root/linux-$rev
variant=${1:-f2a}
case $variant in f2a|f2b) ;; *) exit 2 ;; esac
out=$root/$variant
mkdir -p "$out"
exec 9>"$out/.build.lock"
flock -n 9 || { echo "Build already running" >&2; exit 1; }
if [[ $variant == f2b ]]; then
    kernel/prepare.sh
    src=$root/linux-$rev-f2b
    if [[ ! -d $src ]]; then
        tmp=$(mktemp -d "$root/f2b-src.XXXXXXXX")
        tar -xzf "$root/linux.tar.gz" -C "$tmp" --strip-components=1
        mv "$tmp" "$src"
    fi
    mach=$src/arch/arm/mach-rockchip
    dt=arch/arm/boot/dts/rockchip/rk3128-pomera-dm250.dts
    cp "$root/linux-$rev/$dt" "$src/$dt"
    patch --fuzz=0 -d "$src" -p1 < kernel/f2b/board.patch
    cp kernel/f2b/pomera_sram.c kernel/f2b/pomera_wfi.{h,S} "$mach/"
    cp "$root/linux-$rev/arch/arm/mach-rockchip/Makefile" "$mach/"
    echo 'obj-$(CONFIG_SUSPEND) += pomera_sram.o pomera_wfi.o' >> "$mach/Makefile"
fi
u=$root/tools/usr
if [[ -x $u/bin/arm-linux-gnueabihf-gcc ]]; then
    export LD_LIBRARY_PATH=$u/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    export M4=$u/bin/m4 PATH=$u/bin:$PATH BISON_PKGDATADIR=$u/share/bison
    export HOSTCFLAGS="-isystem $u/include -isystem $u/include/x86_64-linux-gnu"
    export HOSTLDFLAGS="-L$u/lib/x86_64-linux-gnu"
fi
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
export LOCALVERSION=-g${rev:0:12}-$variant
export KBUILD_BUILD_USER=builder KBUILD_BUILD_HOST=pomera-test
build() { make -C "$src" O="$out" -j"${JOBS:-12}" "$@"; }
build dm250_defconfig
build zImage rockchip/rk3128-pomera-dm250.dtb modules
build -s kernelrelease
