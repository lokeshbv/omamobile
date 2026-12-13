#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/led.sh against a stub brightnessctl on PATH and a fake LED node: nothing is really set.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/led"
echo 128 > "$tmp/led/brightness"; echo 255 > "$tmp/led/max_brightness"
calls=$tmp/calls; : > "$calls"
cat > "$tmp/bin/brightnessctl" <<'EOS'
#!/bin/bash
echo "$@" >> "__CALLS__"
# emulate: brightnessctl --device=white:indicator s <n>
while [[ $# -gt 0 ]]; do case $1 in s) echo "${2:-}" > "__LED__/brightness" ;; esac; shift; done
EOS
sed -i "s|__CALLS__|$calls|; s|__LED__|$tmp/led|" "$tmp/bin/brightnessctl"
chmod +x "$tmp/bin/brightnessctl"
run() { PATH="$tmp/bin:$PATH" LED_DIR=$tmp/led bash "$src/backends/led.sh" "$@" || true; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }

eq "$(run get)" '{"available":true,"brightness":128,"max":255}'
eq "$(run set brightness 200)" '{"available":true,"brightness":200,"max":255}'
grep -qF -- "--device=white:indicator s 200" "$calls" || { echo "FAIL: brightnessctl not called as expected" >&2; cat "$calls" >&2; exit 1; }
eq "$(cat $tmp/led/brightness | tr -d '[:space:]')" "200"
eq "$(run set brightness 0)" '{"available":true,"brightness":0,"max":255}'

# out of range and malformed values are rejected before brightnessctl runs
n=$(wc -l < "$calls")
eq "$(run set brightness 256)" '{"error":"bad brightness"}'
eq "$(run set brightness -1)" '{"error":"bad brightness"}'
eq "$(run set brightness abc)" '{"error":"bad brightness"}'
eq "$(run set trigger heartbeat)" '{"error":"usage: set brightness VALUE"}'
eq "$(run)" '{"error":"usage: get | set brightness VALUE"}'
eq "$n" "$(wc -l < "$calls")"
eq "$(cat $tmp/led/brightness | tr -d '[:space:]')" "0"

# no LED node: not available (get still succeeds with available:false)
eq "$(PATH="$tmp/bin:$PATH" LED_DIR=$tmp/nonexistent bash "$src/backends/led.sh" get)" '{"available":false}'
echo "led backend: ok"
