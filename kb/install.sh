#!/bin/sh
set -eu
cd "$(dirname "$0")"
[ "$(id -u)" != 0 ]
dest=$HOME/.local/share/pomera-kb
mkdir -p "$HOME/.local/bin" "$dest"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
gzip -dc /etc/console-setup/cached_ISO-8859-15.acm.gz > "$tmp/map.acm"
for layout in qwerty dvorak; do
    set -- -charmap "$tmp/map.acm" -model jp106 -layout us -option ctrl:nocaps
    if [ "$layout" = dvorak ]; then set -- "$@" -variant dvorak; fi
    ckbcomp "$@" > "$tmp/$layout.map"
    loadkeys -C /dev/tty1 -p "$tmp/$layout.map"
    grep -q '^keycode 58 = Control ' "$tmp/$layout.map"
done
grep -q '^keycode 16 = +0x71 ' "$tmp/qwerty.map"
grep -q '^keycode 31 = +0x73 ' "$tmp/qwerty.map"
grep -q '^keycode 16 = 0x27 ' "$tmp/dvorak.map"
grep -q '^keycode 31 = +0x6f ' "$tmp/dvorak.map"
install -m644 "$tmp/"*.map "$dest/"
install -m755 kb "$HOME/.local/bin/kb"
