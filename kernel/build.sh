#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD/.kernel-build
rev=949ac8dac477f27f4ce4c8b85981f7296f12f64b
src=$root/linux-$rev
out=$root/f2a
mkdir -p "$out"
exec 9>"$out/.build.lock"
flock -n 9 || { echo "Build already running" >&2; exit 1; }
u=$root/tools/usr
if [[ -x $u/bin/arm-linux-gnueabihf-gcc ]]; then
    export LD_LIBRARY_PATH=$u/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    export M4=$u/bin/m4 PATH=$u/bin:$PATH BISON_PKGDATADIR=$u/share/bison
    export HOSTCFLAGS="-isystem $u/include -isystem $u/include/x86_64-linux-gnu"
    export HOSTLDFLAGS="-L$u/lib/x86_64-linux-gnu"
fi
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf-
export LOCALVERSION=-g${rev:0:12}-f2a
export KBUILD_BUILD_USER=builder KBUILD_BUILD_HOST=pomera-test
build() { make -C "$src" O="$out" -j"${JOBS:-12}" "$@"; }
build dm250_defconfig
build zImage rockchip/rk3128-pomera-dm250.dtb modules
build -s kernelrelease
