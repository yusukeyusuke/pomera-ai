#!/bin/sh
# Substitute temporary files and never write the host's CPU settings.
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
sed -e "s|^policy=.*|policy=$d|" -e "s|^saved=.*|saved=$d/saved|" \
    -e 's/$(id -u)/0/' -e "s|/proc/device-tree/compatible|$d/model|" cpu > "$d/cpu"
cd "$d"
grep -Fxq "policy=$d" cpu
grep -Fxq "saved=$d/saved" cpu
echo kingjim,pomera-dm250 > model
echo 1200000 > saved
echo 216000 > scaling_min_freq
echo 1200000 > scaling_max_freq
echo 216000 > scaling_cur_freq
echo ondemand > scaling_governor
echo '216000 408000 1200000' > scaling_available_frequencies
check() {
    sh cpu "$1"
    test "$(cat scaling_max_freq)" = "$2"
    test "$(cat scaling_governor)" = ondemand
}
check eco 216000
check eco 216000
check toggle 1200000
check toggle 216000
check normal 1200000
echo 408000 > scaling_min_freq
if sh cpu eco 2>/dev/null; then exit 1; fi
test "$(cat scaling_max_freq)" = 1200000

# Model a policy whose write is accepted before the new limit is visible.
echo 216000 > scaling_min_freq
sed 's/ > scaling_max_freq$/ > request/' cpu > delayed
cat > sleep <<'MOCK'
#!/bin/sh
echo tick >> ticks
if [ "$(wc -l < ticks)" -eq 3 ] && [ "${STUCK:-0}" = 0 ]; then
    cp request scaling_max_freq
fi
MOCK
chmod +x sleep
export PATH="$d:$PATH"
for mode in eco normal; do
    : > ticks
    sh delayed "$mode"
    test "$(wc -l < ticks)" -eq 3
    cmp request scaling_max_freq
done
: > ticks
if STUCK=1 sh delayed toggle 2>error; then exit 1; fi
test "$(wc -l < ticks)" -eq 20
grep -q 'requested 216000 kHz, observed 1200000 kHz' error
