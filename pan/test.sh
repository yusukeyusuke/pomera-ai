#!/bin/bash
# No real radio or network operations.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH" LOG="$tmp/log" XDG_CONFIG_HOME="$tmp/config"
cat > "$tmp/mock" <<'MOCK'
#!/bin/bash
cmd=${0##*/}
echo "$cmd $*" >> "$LOG"
case "$cmd $*" in
    'bluetooth_power status'|'wifi_power status') echo on ;;
    'bluetoothctl show') echo 'Powered: yes' ;;
    'bluetoothctl devices Paired') echo 'Device 02:00:00:00:00:01 Test' ;;
    'bluetoothctl info '*) echo 'Paired: yes' ;;
    'ip -4 route show default dev wlan0')
        if [[ ${DISCONNECTED:-0} == 0 ]] || grep -q 'device connect wlan0' "$LOG"; then
            echo 'default via test dev wlan0'
        fi ;;
    'nmcli -g GENERAL.STATE device show wlan0') echo '30 (disconnected)' ;;
    'nmcli con show pomera-pan-android') exit 1 ;;
    'nmcli -g GENERAL.IP-IFACE con show '*android) exit 1 ;;
    'nmcli -g GENERAL.IP-IFACE con show '*) echo bnep0 ;;
    'nmcli -t -f PERMISSION,VALUE general permissions') echo org.freedesktop.NetworkManager.network-control:yes ;;
    'python3 - '*) exit "${FAIL:-0}" ;;
    'sudo '*|'ip '*|'nmcli '*) ;;
    *) exit 1 ;;
esac
MOCK
chmod +x "$tmp/mock"
for name in sudo ip nmcli bluetoothctl wifi_power bluetooth_power python3; do ln -s mock "$tmp/$name"; done
./bt add android <<< $'n\n1'
grep -q 'con add .*pomera-pan-android' "$LOG"
./bt up android
grep -q 'con up id pomera-pan-android' "$LOG"
for mode in mobile home; do
    : > "$LOG"
    if FAIL=1 ./net "$mode"; then exit 1; fi
    if grep -Eq 'wifi_power off|con down' "$LOG"; then exit 1; fi
    ./net "$mode"
    if [[ $mode == mobile ]]; then
        grep -q 'python3 - bnep0' "$LOG"
        grep -q 'sudo wifi_power off' "$LOG"
    else
        grep -q 'python3 - wlan0' "$LOG"
        grep -q 'con down id pomera-pan-iphone' "$LOG"
    fi
done
: > "$LOG"
DISCONNECTED=1 ./net home
grep -q 'sudo nmcli --wait 0 device connect wlan0' "$LOG"
grep -q 'python3 - wlan0' "$LOG"
echo OK
