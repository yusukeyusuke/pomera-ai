#!/bin/sh
set -eu
cd "$(dirname "$0")"
[ "$(id -u)" != 0 ] || { echo 'Run as the local user without sudo.' >&2; exit 1; }
user=$(id -un)
case "$user" in ''|-*|*[!a-zA-Z0-9_.-]*) exit 1;; esac
tr '\000' '\n' </proc/device-tree/compatible | grep -qx kingjim,pomera-dm250
test -e /var/lib/pomera/user-firstboot.done
unit=getty@tty1.service
file=/etc/systemd/system/$unit.d/95-pomera-autologin.conf
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/$unit.d"
conf=$tmp/$unit.d/95-pomera-autologin.conf
cat > "$conf" <<CONF
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin $user --noreset --noclear - \${TERM}
RestartSec=2
CONF
if [ -e "$file" ]; then cmp "$conf" "$file"; fi
if [ "${1:-}" = remove ]; then
    sudo rm -f "$file"
    sudo systemctl daemon-reload
    sed -i '/^# BEGIN pomera-ai fbterm$/,/^# END pomera-ai fbterm$/d' "$HOME/.profile"
    echo 'Removed. Reboot to return to the login prompt.'
    exit 0
fi
test "$(getent passwd "$user" | cut -d: -f7)" = /bin/bash
test ! -e "$HOME/.bash_profile" && test ! -e "$HOME/.bash_login" || exit 1
test -f "$HOME/.profile"
for cmd in fbterm tmux uim-fep; do command -v "$cmd" >/dev/null; done
test -r "$HOME/.config/pomera-battery/tmux.conf"
SYSTEMD_UNIT_PATH="$tmp:" systemd-analyze verify --man=no "$unit"
cp "$HOME/.profile" "$tmp/profile"
if ! grep -qx '# BEGIN pomera-ai fbterm' "$tmp/profile"; then
    printf '\n' >> "$tmp/profile"
    cat profile >> "$tmp/profile"
fi
bash -n "$tmp/profile"
if [ "${1:-}" = check ]; then cat "$conf"; exit 0; fi
sudo -v
if [ ! -e "$HOME/.profile.before-pomera" ]; then cp -p "$HOME/.profile" "$HOME/.profile.before-pomera"; fi
cat "$tmp/profile" > "$HOME/.profile"
sudo install -Dm644 "$conf" "$file"
sudo systemctl daemon-reload
systemctl show "$unit" -p ExecStart --value | grep -F -- "--autologin $user "
echo 'Installed. Reboot to test.'
