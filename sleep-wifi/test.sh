#!/bin/sh
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
export PATH="$d:$PATH"
sed -e "s|^state=.*|state=$d/restore|" -e "s|^power=.*|power=$d/radio|" pomera-sleep-wifi > "$d/hook"
cd "$d"
grep -Fxq "power=$d/radio" hook
grep -Fxq "state=$d/restore" hook
printf '#!/bin/sh\necho "b ${RADIO:-true}"\n' > busctl
cat > radio <<'MOCK'
#!/bin/sh
case "$1" in
    status) cat current ;;
    on|off) echo "$1" >> calls; echo "$1" > current
        if [ "${FAIL:-}" = "$1" ]; then exit 1; fi ;;
esac
MOCK
chmod +x radio busctl
echo off > current
sh hook pre; sh hook post
echo on > current
RADIO=false sh hook pre; sh hook post
sh hook check
test ! -e calls
sh hook pre
test "$(cat current)" = off
sh hook post; sh hook post
test "$(cat current)" = on
test "$(wc -l < calls)" -eq 2
FAIL=off sh hook pre
test "$(cat current)" = on
test ! -e restore
echo OK
