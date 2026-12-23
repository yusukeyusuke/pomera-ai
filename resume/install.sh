#!/bin/sh
set -eu
cd "$(dirname "$0")"
unit=pomera-resume.service
if [ "${1:-}" = remove ]; then
    systemctl disable "$unit"
    rm -f "/etc/systemd/system/$unit" /usr/local/libexec/pomera-resume
    systemctl daemon-reload
    exit 0
fi
install -D -m755 pomera-resume /usr/local/libexec/pomera-resume
install -m644 "$unit" "/etc/systemd/system/$unit"
systemctl daemon-reload
systemctl enable "$unit"
systemctl is-enabled "$unit"
