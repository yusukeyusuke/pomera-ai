#!/bin/sh
set -eu
cd "$(dirname "$0")"
base=/etc/systemd/system
boost=$base/pomera-boot-boost.service
eco=$base/pomera-cpu.service.d/90-pomera-boot.conf
radio=$base/pomera-cpu.service.d/91-pomera-radio.conf
console=$base/getty@tty1.service.d/90-pomera-console.conf
if [ "${1:-}" = remove ]; then
    rm -f "$boost" "$eco" "$radio" "$console"
    systemctl daemon-reload
    exit 0
fi
tr '\000' '\n' </proc/device-tree/compatible | grep -qx kingjim,pomera-dm250
systemctl is-enabled --quiet pomera-cpu.service
test -x /usr/local/bin/cpu
policy=/sys/devices/system/cpu/cpufreq/policy0
for gov in performance ondemand; do grep -qw "$gov" "$policy/scaling_available_governors"; done
test "$(cat "$policy/scaling_governor")" = ondemand
test "$(cat "$policy/cpuinfo_max_freq")" = 1200000
test -e /var/lib/pomera/user-firstboot.done
for file in "$boost" "$eco" "$radio" "$console"; do
    if [ -e "$file" ]; then cmp "${file##*/}" "$file"; fi
done
install -Dm644 90-pomera-boot.conf "$eco"
install -Dm644 91-pomera-radio.conf "$radio"
install -Dm644 90-pomera-console.conf "$console"
install -Dm644 pomera-boot-boost.service "$boost"
systemctl daemon-reload
systemctl show pomera-cpu.service -p After -p Wants
echo 'Installed. Changes take effect on next boot.'
