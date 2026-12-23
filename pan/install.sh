#!/bin/bash
set -eu
cd "$(dirname "$0")"
bin=$HOME/.local/bin
mkdir -p "$bin"
for cmd in bt net; do
    if [[ -e $bin/$cmd ]] && ! cmp -s "$cmd" "$bin/$cmd" && ! grep -q '^# pomera-ai PAN helper$' "$bin/$cmd"; then
        echo "Existing file: $bin/$cmd" >&2
        exit 1
    fi
done
if [[ -f $bin/pomera-pan ]]; then cp -pn "$bin/pomera-pan" "$bin/pomera-pan.before-shortcuts"; fi
install -m755 bt net pomera-pan "$bin/"
if ! grep -q '^# pomera-ai user commands$' ~/.bashrc; then
    cp -pn ~/.bashrc ~/.bashrc.before-pan
    cat >> ~/.bashrc <<'RC'

# pomera-ai user commands
case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$PATH:$HOME/.local/bin" ;;
esac
RC
fi
