#!/bin/sh
set -eu
cd "$(dirname "$0")"
check() {
    expected=$1
    shift
    result=$(printf '%s\n' "$@" | sh network /dev/stdin)
    [ "$expected" = "$result" ] || { echo "$expected != $result"; exit 1; }
}
wifi='wlan0 00000000 0 0003 0 0 600 00000000'
bt='bnep0 00000000 0 0003 0 0 750 00000000'
check OFFLINE 'wlan0 0032A8C0 0 0001 0 0 600 00FFFFFF'
check WiFi "$wifi"
check BT "$bt"
check 'WiFi +BT' "$bt" "$wifi"
check 'BT +WiFi' "$wifi" 'bnep1 00000000 0 0003 0 0 100 00000000'
