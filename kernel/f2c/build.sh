#!/bin/bash
set -eu
cd "$(dirname "$0")/../.."
root=$PWD/.kernel-build
out=$root/f2c
u=$root/tools/usr
if [[ -x $u/bin/arm-linux-gnueabihf-gcc ]]; then
    export LD_LIBRARY_PATH=$u/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
    export PATH=$u/bin:$PATH
fi
mkdir -p "$out"
cp kernel/f2c/{Makefile,pomera_ddr.c,pomera_peri.c,peri_cycle.h,park.c,rendezvous.S,rendezvous.h} "$out/"
make -C "$root/f2b" M="$out" ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- modules
for mod in pomera_ddr pomera_peri pomera_park; do
    test "$(modinfo -F vermagic "$out/$mod.ko" | cut -d' ' -f1)" = 6.18.63-g949ac8dac477-f2b
done
