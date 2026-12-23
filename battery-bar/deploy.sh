#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
target=${1:?Usage: bash deploy.sh user@host}
tar -cf - status tmux.conf install.sh | ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=6 "$target" '
set -e
test "$(hostname)" = pomera
tmp=$(mktemp -d)
trap '\''rm -f "$tmp/status" "$tmp/tmux.conf" "$tmp/install.sh"; rmdir "$tmp"'\'' EXIT
tar -xf - -C "$tmp"
sh "$tmp/install.sh"
'
