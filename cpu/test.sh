#!/bin/sh
# Substitute temporary files and never write the host's CPU settings.
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
sed -e "s|^policy=.*|policy=$d|" -e "s|^saved=.*|saved=$d/saved|" \
    -e 's/$(id -u)/0/' -e "s|/proc/device-tree/compatible|$d/model|" cpu > "$d/cpu"
cd "$d"
grep -Fxq "policy=$d" cpu
grep -Fxq "saved=$d/saved" cpu
echo kingjim,pomera-dm250 > model
echo 1200000 > saved
echo 216000 > scaling_min_freq
echo 1200000 > scaling_max_freq
echo 216000 > scaling_cur_freq
echo ondemand > scaling_governor
echo '216000 408000 1200000' > scaling_available_frequencies
check() {
    sh cpu "$1"
    test "$(cat scaling_max_freq)" = "$2"
    test "$(cat scaling_governor)" = ondemand
}
check eco 216000
check eco 216000
check toggle 1200000
check toggle 216000
check normal 1200000
echo 408000 > scaling_min_freq
if sh cpu eco 2>/dev/null; then exit 1; fi
test "$(cat scaling_max_freq)" = 1200000
