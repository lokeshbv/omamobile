#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/bluetooth.sh against stand-in bluetoothctl/timeout first on PATH: no real
# adapter, discovery or pairing is touched. The fake keeps devices as tab-separated
# rows (mac, name, paired, connected) and power/discovery in state files.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
bin=$tmp/bin; mkdir -p "$bin"
printf 'AA:BB:CC:DD:EE:01\tHeadphones\tyes\tyes\nAA:BB:CC:DD:EE:02\tKeyboard\tyes\tno\nAA:BB:CC:DD:EE:03\tBoom "Box"\tno\tno\nAA:BB:CC:DD:EE:04\tMystery\tno\tno\n' > "$tmp/devices"
echo yes > "$tmp/powered"; echo no > "$tmp/discovering"; : > "$tmp/bt.log"

cat > "$bin/bluetoothctl" <<EOT
#!/bin/bash
printf 'bluetoothctl %s\n' "\$*" >> "$tmp/bt.log"
if [[ -e "$tmp/no-controller" ]]; then echo "No default controller available"; exit 1; fi
find_dev() { awk -F '\t' -v m="\$1" '\$1 == m' "$tmp/devices"; }
set_field() { awk -F '\t' -v OFS='\t' -v m="\$1" -v f="\$2" -v v="\$3" '\$1 == m { \$f = v } { print }' "$tmp/devices" > "$tmp/devices.new" && mv "$tmp/devices.new" "$tmp/devices"; }
case \${1:-} in
  show)
    echo "Controller AA:BB:CC:DD:EE:00 (public)"
    echo "	Name: phone"
    printf '\tPowered: %s\n' "\$(cat "$tmp/powered")"
    printf '\tDiscovering: %s\n' "\$(cat "$tmp/discovering")"
    ;;
  devices|paired-devices)
    while IFS=\$'\t' read -r mac name paired conn; do
      [[ -n \$mac ]] || continue
      if [[ \$1 == paired-devices && \$paired != yes ]]; then continue; fi
      if [[ -n \$name ]]; then printf 'Device %s %s\n' "\$mac" "\$name"; else printf 'Device %s\n' "\$mac"; fi
    done < "$tmp/devices"
    ;;
  info)
    row=\$(find_dev "\${2:-}")
    [[ -n \$row ]] || exit 1
    IFS=\$'\t' read -r mac name paired conn <<< "\$row"
    printf 'Device %s (public)\n' "\$mac"
    [[ -n \$name ]] && printf '\tName: %s\n' "\$name"
    printf '\tPaired: %s\n\tConnected: %s\n' "\$paired" "\$conn"
    ;;
  power) echo "\$2" | sed 's/on/yes/;s/off/no/' > "$tmp/powered"; [[ \$2 == off ]] && echo no > "$tmp/discovering"; echo "Changed power state to \$2" ;;
  scan)
    if [[ \${2:-} == on ]]; then
      [[ ! -e "$tmp/scan.fail" ]] || exit 1
      if [[ -e "$tmp/scan.slow" ]]; then sleep 2; fi
      echo yes > "$tmp/discovering"; echo "[CHG] Discovery started"
    else echo no > "$tmp/discovering"; echo "[CHG] Discovery stopped"; fi
    ;;
  pair)
    [[ ! -e "$tmp/pair.fail" ]] || { echo "Failed to pair"; exit 1; }
    set_field "\${2:-}" 3 yes; echo "Pairing successful" ;;
  trust) echo "Changed truststate to trusted" ;;
  connect)
    [[ ! -e "$tmp/connect.fail" ]] || exit 1
    set_field "\${2:-}" 4 yes; echo "Connected: yes" ;;
  disconnect) set_field "\${2:-}" 4 no; echo "Disconnected" ;;
  *) exit 1 ;;
esac
EOT

cat > "$bin/timeout" <<EOT
#!/bin/bash
printf 'timeout %s\n' "\$*" >> "$tmp/bt.log"
secs=\$1; shift; exec "\$@"
EOT
chmod +x "$bin/bluetoothctl" "$bin/timeout"

run() { PATH="$bin:$PATH" bash "$src/backends/bluetooth.sh" "$@" || true; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }

# get: paired first (connected first within), then discovered; a quote in a name is escaped
eq "$(run get)" '{"available":true,"powered":true,"discovering":false,"devices":[{"token":"d0","name":"Headphones","paired":true,"connected":true},{"token":"d1","name":"Keyboard","paired":true,"connected":false},{"token":"d2","name":"Boom \"Box\"","paired":false,"connected":false},{"token":"d3","name":"Mystery","paired":false,"connected":false}]}'

# scan on goes through the backend's timeout, never open-ended; scan off stops it
run set scan on >/dev/null
grep -Fxq 'timeout 12 bluetoothctl scan on' "$tmp/bt.log" ||
  { echo "FAIL: scan on was not time-boxed" >&2; exit 1; }
eq "$(run get)" '{"available":true,"powered":true,"discovering":true,"devices":[{"token":"d0","name":"Headphones","paired":true,"connected":true},{"token":"d1","name":"Keyboard","paired":true,"connected":false},{"token":"d2","name":"Boom \"Box\"","paired":false,"connected":false},{"token":"d3","name":"Mystery","paired":false,"connected":false}]}'
run set scan off >/dev/null
grep -Fxq 'bluetoothctl scan off' "$tmp/bt.log" || { echo "FAIL: scan off" >&2; exit 1; }

# pair by token: the backend resolves d2 to the MAC itself and trusts it after pairing
run set pair d2 >/dev/null
grep -Fxq 'bluetoothctl pair AA:BB:CC:DD:EE:03' "$tmp/bt.log" ||
  { echo "FAIL: pair did not resolve d2" >&2; exit 1; }
grep -Fxq 'bluetoothctl trust AA:BB:CC:DD:EE:03' "$tmp/bt.log" ||
  { echo "FAIL: pair did not trust" >&2; exit 1; }
eq "$(run get)" '{"available":true,"powered":true,"discovering":false,"devices":[{"token":"d0","name":"Headphones","paired":true,"connected":true},{"token":"d1","name":"Keyboard","paired":true,"connected":false},{"token":"d2","name":"Boom \"Box\"","paired":true,"connected":false},{"token":"d3","name":"Mystery","paired":false,"connected":false}]}'

# connect and disconnect by token
run set connect d1 >/dev/null
grep -Fxq 'bluetoothctl connect AA:BB:CC:DD:EE:02' "$tmp/bt.log" ||
  { echo "FAIL: connect did not resolve d1" >&2; exit 1; }
run set disconnect d0 >/dev/null
grep -Fxq 'bluetoothctl disconnect AA:BB:CC:DD:EE:01' "$tmp/bt.log" ||
  { echo "FAIL: disconnect did not resolve d0" >&2; exit 1; }

# power off: the page can still see the adapter exists; actions needing the radio refuse
run set power off >/dev/null
grep -Fxq 'bluetoothctl power off' "$tmp/bt.log" || { echo "FAIL: power off" >&2; exit 1; }
eq "$(run set scan on)" '{"error":"Bluetooth is off"}'
eq "$(run set pair d3)" '{"error":"Bluetooth is off"}'
run set power on >/dev/null

# failures are reported, bad tokens and keys change nothing
touch "$tmp/pair.fail"; eq "$(run set pair d3)" '{"error":"could not pair that device"}'; rm "$tmp/pair.fail"
touch "$tmp/connect.fail"; eq "$(run set connect d3)" '{"error":"could not connect to that device"}'; rm "$tmp/connect.fail"
touch "$tmp/scan.fail"; eq "$(run set scan on)" '{"error":"could not start scanning"}'; rm "$tmp/scan.fail"
eq "$(run set connect x1)" '{"error":"bad token"}'
eq "$(run set connect d99)" '{"error":"device not found"}'
eq "$(run set connect AA:BB:CC:DD:EE:01)" '{"error":"bad token"}'
eq "$(run set power maybe)" '{"error":"bad value"}'
eq "$(run set foo bar)" '{"error":"unknown key"}'
eq "$(run nonsense)" '{"error":"usage: get|set power on|off|set scan on|off|set pair TOKEN|set connect TOKEN|set disconnect TOKEN"}'

# no controller, and no bluetoothctl at all: unavailable, and set refuses
touch "$tmp/no-controller"
eq "$(run get)" '{"available":false,"powered":false,"discovering":false,"devices":[]}'
eq "$(run set power on)" '{"error":"Bluetooth is unavailable on this phone"}'
rm "$tmp/no-controller"
mkdir -p "$tmp/emptybin"
eq "$(PATH="$tmp/emptybin" /bin/bash "$src/backends/bluetooth.sh" get)" '{"available":false,"powered":false,"discovering":false,"devices":[]}'
eq "$(PATH="$tmp/emptybin" /bin/bash "$src/backends/bluetooth.sh" set power on)" '{"error":"Bluetooth is unavailable on this phone"}'

# installed path and mode; install needs GNU realpath -m (noted, not faked, without it)
stage=$tmp/stage; mkdir -p "$tmp/build"; : > "$tmp/build/omamobile-settings"
if realpath -m "$stage" >/dev/null 2>&1; then
  OMAMOBILE_SETTINGS_BUILD_DIR=$tmp/build "$src/install" "$stage"
  [[ -f $stage/usr/lib/omamobile-settings/backends/bluetooth.sh ]] || { echo "FAIL: install stages bluetooth.sh" >&2; exit 1; }
  eq "$(stat -c %a "$stage/usr/lib/omamobile-settings/backends/bluetooth.sh")" 755
else
  echo "note: install staging not checked on this host (no GNU realpath -m)"
fi
echo "bluetooth backend: ok"
