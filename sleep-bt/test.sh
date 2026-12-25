#!/bin/sh
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export PATH="$d:$PATH"
sed -e "s|^power=.*|power=$d/radio|" -e "s|^wifi=.*|wifi=$d/wifi|" \
    -e "s|^state=.*|state=$d/state|" -e "s|^report=.*|report=$d/report|" \
    -e "s|^node=.*|node=$d/node|" -e "s|^adapters=.*|adapters=$d|" pomera-sleep-bt > "$d/hook"
cd "$d"
grep -Fxq "power=$d/radio" hook
mkdir -p node hci2/device
ln -s "$d/node" hci2/device/of_node
printf '#!/bin/sh\necho "b ${BLUE:-true}"\n' > busctl
printf '#!/bin/sh\ncat wireless\n' > wifi
cat > radio <<'MOCK'
#!/bin/sh
case "$1" in
    status) cat current ;;
    on|off) echo "$1" >> calls; echo "$1" > current
        if [ "${FAIL:-}" = "$1" ]; then exit 1; fi ;;
esac
MOCK
chmod +x radio busctl wifi
echo off > wireless
echo off > current
sh hook pre; sh hook post
echo on > current
BLUE=false sh hook pre; sh hook post
sh hook check
test ! -e calls
sh hook pre
test "$(cat current)" = off
echo on > wireless
sh hook post
grep -q 'pre wifi=off bt=off stopped' report
grep -q 'post wifi=on bt=on restored' report
sh hook post
test "$(wc -l < calls)" -eq 2
FAIL=off sh hook pre
test "$(cat current)" = on
test ! -e state
sh hook pre
FAIL=on sh hook post
grep -q 'post wifi=on bt=on restored' report
test ! -e state
touch state
sh hook reconcile
test ! -e state
touch state
sh hook pre
test "$(cat current)" = off
BLUE=false sh hook post && exit 1
grep -q 'restore-failed' report
test -e state
BLUE=false sh hook pre
test ! -e state
grep -q 'pre .* skipped' report
echo OK
