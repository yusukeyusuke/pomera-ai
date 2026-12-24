#!/bin/bash
set -eu
cd "$(dirname "$0")"
# Use a pseudo-terminal, dummy fbterm and simulated tty name.
if [[ ! -t 0 ]]; then
    exec script -qec 'bash test.sh' /dev/null
fi
export HOME=$(mktemp -d)
trap 'rm -rf "$HOME"' EXIT
unset SSH_CONNECTION SSH_TTY TMUX POMERA_FBTERM_STARTED
tty() { echo "$terminal"; }
fbterm() { echo called >> "$HOME/result"; }
terminal=/dev/tty2
source profile
terminal=/dev/tty1
SSH_CONNECTION=remote source profile
SSH_TTY=/dev/pts/1 source profile
TMUX=active source profile
touch "$HOME/.no-fbterm"
source profile
rm "$HOME/.no-fbterm"
test ! -e "$HOME/result"
source profile
source profile
test "$(wc -l < "$HOME/result")" -eq 1
echo OK
