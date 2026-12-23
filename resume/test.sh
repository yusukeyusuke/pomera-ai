#!/bin/sh
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH" LOG="$tmp/log"
printf '#!/bin/sh\nexit 0\n' > "$tmp/sleep"
cat > "$tmp/busctl" <<'MOCK'
#!/bin/sh
case "$*" in
  *"get-property "*" State")
    if [ -f "$LOG" ]; then echo "u 40"; else echo "u $STATE"; fi ;;
  *"get-property "*" NetworkingEnabled") echo "b $ENABLED" ;;
  *"call "*" Sleep b false") echo wake >> "$LOG" ;;
  *) exit 1 ;;
esac
MOCK
chmod +x "$tmp/sleep" "$tmp/busctl"
for state in 70 40 30; do STATE=$state ENABLED=true sh pomera-resume; done
STATE=10 ENABLED=false sh pomera-resume
test ! -e "$LOG"
STATE=10 ENABLED=true sh pomera-resume
test "$(cat "$LOG")" = wake
