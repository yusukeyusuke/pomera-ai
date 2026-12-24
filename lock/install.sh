#!/bin/sh
set -eu
cd "$(dirname "$0")"
unit=pomera-lock.service
dest=/etc/systemd/system/$unit
if [ "${1:-}" = remove ]; then
    sudo systemctl disable "$unit"
    sudo rm -f "$dest"
    sudo systemctl daemon-reload
    exit 0
fi
[ -z "${SSH_CONNECTION:-}" ] && [ -t 0 ] || { echo 'Run from the built-in console.' >&2; exit 1; }
[ "$(cat /sys/class/tty/tty0/active)" = tty1 ] && [ -O /dev/tty1 ] || {
    echo 'Run as the tty1 owner, without sudo.' >&2
    exit 1
}
if [ -e "$dest" ]; then cmp "$unit" "$dest"; fi
if [ ! -x /usr/bin/physlock ]; then
    sudo apt-get install --no-remove -y physlock
fi
systemd-analyze verify --man=no "$PWD/$unit" systemd-suspend.service
sudo install -m644 "$unit" "$dest"
sudo systemctl daemon-reload
echo 'Testing lock. Unlock with your Linux password, then type yes.'
sudo systemctl start "$unit"
while systemctl is-active --quiet "$unit"; do sleep 1; done
[ "$(systemctl show -p Result --value "$unit")" = success ]
printf 'Did the lock screen appear and unlock correctly? [yes/N] '
read -r reply
[ "$reply" = yes ] || { echo 'Not enabling automatic locking.'; exit 1; }
sudo systemctl enable "$unit"
systemctl show sleep.target -p Requires --value | grep -Fw "$unit"
echo 'Enabled. No reboot required.'
