#!/bin/bash
# Download and verify the source archive. No sudo or device access.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .kernel-build
cd .kernel-build
rev=949ac8dac477f27f4ce4c8b85981f7296f12f64b
sha=0eafa6e1f76d6a80cc6bac1a64ddcc9b4ae87b5fa9d65e452ca149a3211c4c57
if [[ ! -f linux.tar.gz ]]; then
    curl -fLsS --retry 2 "https://codeload.github.com/ichinomoto/linux/tar.gz/$rev" -o linux.tar.gz.part
    mv linux.tar.gz.part linux.tar.gz
fi
echo "$sha  linux.tar.gz" | sha256sum -c -
if [[ ! -e linux-$rev ]]; then
    tmp=$(mktemp -d ./extract.XXXXXXXX)
    tar -xzf linux.tar.gz -C "$tmp"
    mv "$tmp/linux-$rev" .
    rmdir "$tmp"
fi
test -s "linux-$rev/arch/arm/configs/dm250_defconfig"
