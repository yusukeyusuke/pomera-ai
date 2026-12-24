#!/bin/sh
set -eu
cd "$(dirname "$0")"
gen=/etc/systemd/system-generators/pomera-local-login
unit=systemd-user-sessions.service
if [ "${1:-}" = remove ]; then
    rm -f "$gen"
    systemctl daemon-reload
    exit 0
fi
test ! -e /etc/systemd/system/$unit
if [ -e "$gen" ]; then cmp pomera-local-login "$gen"; fi
test -x ./pomera-local-login
d=$(mktemp -d)
trap 'rm -f "$d/$unit"; rmdir "$d"' EXIT
./pomera-local-login "$d"
test -s "$d/$unit"
SYSTEMD_UNIT_PATH="$d:" systemd-analyze verify --man=no "$unit" getty@tty1.service graphical.target
install -Dm755 pomera-local-login "$gen"
systemctl daemon-reload
if [ "$(systemctl show -p FragmentPath --value "$unit")" != "/run/systemd/generator/$unit" ] ||
    systemctl show -p After --value "$unit" | grep -qw 'network.target'; then
    rm -f "$gen"
    systemctl daemon-reload
    echo 'Ordering unchanged. Restored vendor unit.' >&2
    exit 1
fi
echo 'Installed. Reboot to measure.'
