#!/bin/sh
set -eu
cd "$(dirname "$0")"
unit=systemd-suspend.service
script=/usr/local/libexec/pomera-sleep-bt
conf=/etc/systemd/system/$unit.d/20-pomera-bt.conf
for path in "$script" "$conf"; do
    if [ -e "$path" ]; then grep -qx '# pomera-ai: suspend Bluetooth' "$path"; fi
done
if [ "${1:-}" = remove ]; then
    if [ -f /run/pomera-sleep-bt.restore ]; then "$script" post; fi
    rm -f "$conf" "$script"
    systemctl daemon-reload
    exit 0
fi
tr '\000' '\n' </proc/device-tree/compatible | grep -qx kingjim,pomera-dm250
test -x /usr/local/bin/wifi_power
test -x /usr/local/bin/bluetooth_power
test "$(systemctl show "$unit" -p RemainAfterExit --value)" = no
test "$(systemctl show "$unit" -p Type --value)" = oneshot
sh pomera-sleep-bt check
install -Dm755 pomera-sleep-bt "$script"
"$script" reconcile
install -Dm644 20-pomera-bt.conf "$conf"
systemctl daemon-reload
systemctl show "$unit" -p ExecStartPre --value | grep -Fq "$script pre"
systemctl show "$unit" -p ExecStopPost --value | grep -Fq "$script post"
echo 'Installed. No reboot required.'
