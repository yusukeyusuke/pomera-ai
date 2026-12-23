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
    'sleep 1') ;;
    'ip -4 route show default dev wlan0') echo 'default via test dev wlan0' ;;
    'nmcli -g GENERAL.STATE device show wlan0')
        if [[ ${DISCONNECTED:-0} == 0 ]] || grep -q '^activated$' "$LOG"; then
            echo '100 (connected)'
        elif [[ $(grep -c GENERAL.STATE "$LOG") -gt 2 ]]; then
            echo '30 (disconnected)'
        else
            exit 1
        fi ;;
    'nmcli -g CONNECTIONS.AVAILABLE-CONNECTIONS device show wlan0')
        if [[ ${DISCONNECTED:-0} != 2 && $(grep -c AVAILABLE-CONNECTIONS "$LOG") -ge 2 ]]; then
            echo '00000000-0000-0000-0000-000000000001 | saved'
        fi ;;
    'nmcli -g connection.autoconnect con show uuid '*) echo yes ;;
    'sudo nmcli --wait 0 con up uuid '*)
        if [[ $(grep -c 'ifname wlan0' "$LOG") == 1 ]]; then exit 1; fi
        echo activated >> "$LOG" ;;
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
for name in sleep sudo ip nmcli bluetoothctl wifi_power bluetooth_power python3; do ln -s mock "$tmp/$name"; done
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
[[ $(grep -c 'ifname wlan0' "$LOG") == 2 ]]
if grep -q 'device connect wlan0' "$LOG"; then exit 1; fi
grep -q 'python3 - wlan0' "$LOG"
: > "$LOG"
if DISCONNECTED=2 ./net home 2>/dev/null; then exit 1; fi
if grep -Eq 'con up|con down|route show' "$LOG"; then exit 1; fi
echo OK
