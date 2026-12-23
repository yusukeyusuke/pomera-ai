#!/bin/sh
# Run as the Pomera user. Only system changes use sudo.
set -eu
. /etc/os-release
[ "$ID" = debian ] && [ "$VERSION_CODENAME" = trixie ] || exit 1
test -c /dev/net/tun
if ! command -v tailscale >/dev/null; then
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/key.gpg" "$tmp/tailscale.list"; rmdir "$tmp"' EXIT
    base=https://pkgs.tailscale.com/stable/debian
    wget -q --timeout=20 -O "$tmp/key.gpg" "$base/trixie.noarmor.gpg"
    fingerprint=$(gpg --show-keys --with-colons "$tmp/key.gpg" | awk -F: '$1=="fpr"{print $10}')
    [ "$fingerprint" = "$(printf '2596A99EAAB33821893C0A79458CA832957F5868\n2F625B3A774B946822EDDBEEB1547A3DDAAF03C6')" ] || {
        echo 'Unexpected signing key. Check the Tailscale repository.' >&2
        exit 1
    }
    key=/usr/share/keyrings/tailscale-archive-keyring.gpg
    list=/etc/apt/sources.list.d/tailscale.list
    echo "deb [signed-by=$key] $base trixie main" > "$tmp/tailscale.list"
    for pair in "key.gpg:$key" "tailscale.list:$list"; do
        dest=${pair#*:}
        src=$tmp/${pair%:*}
        if [ -e "$dest" ]; then cmp "$src" "$dest"; else sudo install -m644 "$src" "$dest"; fi
    done
    # APT list cleanup removes indexes for sources excluded from an update.
    sudo apt-get update
    sudo apt-get install --no-remove -y tailscale
fi
sudo systemctl enable --now tailscaled
sudo tailscale up --accept-dns=false
tailscale ip -4
