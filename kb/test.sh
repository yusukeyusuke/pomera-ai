#!/bin/sh
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp PATH="$tmp:$PATH"
dir=$HOME/.local/share/pomera-kb
mkdir -p "$dir"
printf 'keycode  16 = +0x0b71\nkeycode  31 = +0x0b73\n' > "$dir/qwerty.map"
printf 'keycode  16 = 0x0027\nkeycode  31 = +0x0b6f\n' > "$dir/dvorak.map"
printf '#!/bin/sh\ncat "$HOME/current"\n' > "$tmp/dumpkeys"
printf '#!/bin/sh\ntest "$*" = "/usr/bin/loadkeys -q -C /dev/tty1 -" || exit 1\ncat > "$HOME/current"\n' > "$tmp/sudo"
chmod +x "$tmp/dumpkeys" "$tmp/sudo"
touch "$tmp/current"
if ./kb toggle 2>/dev/null; then exit 1; fi
test "$(./kb dvorak)" = dvorak
test "$(./kb)" = dvorak
test "$(./kb toggle)" = qwerty
test "$(./kb toggle)" = dvorak
test "$(./kb qwerty)" = qwerty
echo OK
