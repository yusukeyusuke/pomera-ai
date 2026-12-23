#!/bin/sh
set -eu
cd "$(dirname "$0")"
unit=pomera-cpu.service
saved=/etc/pomera-cpu-max-khz
policy=/sys/devices/system/cpu/cpufreq/policy0
tr '\000' '\n' </proc/device-tree/compatible | grep -qx kingjim,pomera-dm250
test "$(cat "$policy/scaling_min_freq")" = 216000
grep -qw 216000 "$policy/scaling_available_frequencies"
if [ ! -e "$saved" ]; then
    read -r maximum < "$policy/scaling_max_freq"
    test "$maximum" -gt 216000
    grep -qw "$maximum" "$policy/scaling_available_frequencies"
    printf '%s\n' "$maximum" > "$saved"
fi
install -m755 cpu /usr/local/bin/cpu
install -m644 "$unit" "/etc/systemd/system/$unit"
systemctl daemon-reload
systemctl enable "$unit"
systemctl start "$unit"
/usr/local/bin/cpu
