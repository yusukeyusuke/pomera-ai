#!/bin/sh
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
sed -e "s|^base=.*|base=$d|" -e "s|^count=.*|count=$d/count|" \
    -e "s|^state=.*|state=$d/state|" -e "s|^log=.*|log=$d/history|" \
    -e "s|/proc/uptime|$d/up|g" pomera-sleep-log > "$d/hook"
sed "s|/var/lib/pomera-sleep/history.tsv|$d/history|" sleep-log > "$d/view"
cd "$d"
mkdir BATTERY AC USB
echo 0 > AC/online
echo 0 > USB/online
echo 0 > count
echo 80 > BATTERY/capacity
echo Discharging > BATTERY/status
echo 4600000 > BATTERY/charge_now
echo '10.00 20' > up
touch history
sh hook pre suspend
sh hook post suspend
test ! -s history
sh hook pre suspend
echo 1 > count
echo 79 > BATTERY/capacity
echo 4550000 > BATTERY/charge_now
echo '7210.00 7300' > up
sh hook post suspend
sh hook post suspend
test "$(wc -l < history)" -eq 1
python3 -I view | grep '25.0mA'
sh hook pre suspend
echo 2 > count
echo '7230.00 7400' > up
sh hook post suspend
python3 -I view 1 | grep SHORT
sh hook pre suspend
echo 3 > count
echo 1 > AC/online
echo '10830.00 7400' > up
sh hook post suspend
python3 -I view 1 | grep AC
