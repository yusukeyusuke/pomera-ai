#!/bin/sh
set -eu
cd "$(dirname "$0")"
for cmd in tmux fbterm uim-fep; do command -v "$cmd" >/dev/null; done
/usr/local/bin/battery --details | grep '^capacity:'
dir=$HOME/.config/pomera-battery
mkdir -p "$dir"
install -m 644 status network tmux.conf "$dir/"
if ! grep -q '^# pomera-battery$' "$HOME/.bashrc"; then
    cp -p "$HOME/.bashrc" "$dir/bashrc.before"
    cat >> "$HOME/.bashrc" <<'RC'

# pomera-battery
alias fbterm='LANG=ja_JP.UTF-8 fbterm -- tmux -L pomera-battery -f "$HOME/.config/pomera-battery/tmux.conf" new-session uim-fep'
# end pomera-battery
RC
fi
sh "$dir/status"
