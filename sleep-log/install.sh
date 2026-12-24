#!/bin/sh
set -eu
cd "$(dirname "$0")"
hook=/usr/lib/systemd/system-sleep/pomera-sleep-log
viewer=/usr/local/bin/sleep-log
dir=/var/lib/pomera-sleep
for path in "$hook" "$viewer"; do
    if [ -e "$path" ]; then grep -qx '# pomera-ai: suspend logger' "$path"; fi
done
if [ "${1:-}" = remove ]; then
    rm -f "$hook" "$viewer"
    exit 0
fi
tr '\000' '\n' </proc/device-tree/compatible | grep -qx kingjim,pomera-dm250
group=$(id -gn "${SUDO_USER:?Run with sudo from your login account}")
for file in BATTERY/charge_now BATTERY/capacity BATTERY/status USB/online AC/online; do
    test -r "/sys/class/power_supply/$file"
done
test -r /sys/power/suspend_stats/success
install -d -m750 -o root -g "$group" "$dir"
touch "$dir/history.tsv"
chown root:"$group" "$dir/history.tsv"
chmod 640 "$dir/history.tsv"
install -Dm755 sleep-log "$viewer"
install -Dm755 pomera-sleep-log "$hook"
"$viewer"
