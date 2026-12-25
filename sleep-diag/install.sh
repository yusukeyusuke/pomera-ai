#!/bin/sh
set -eu
cd "$(dirname "$0")"
install -Dm755 sleep-diag /usr/local/bin/sleep-diag
install -Dm755 pomera-sleep-diag /usr/lib/systemd/system-sleep/pomera-sleep-diag
