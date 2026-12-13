#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/battery.sh against a scratch root holding a fake sysfs (a copy of the script with `fake` set):
# no real power supply is read and nothing is written.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
root=$tmp/root
sed "s|^fake=.*|fake=$root|" "$src/backends/battery.sh" > "$tmp/battery.sh"
grep -q "^fake=$root" "$tmp/battery.sh"
run() { bash "$tmp/battery.sh" "$@" || true; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }

# no supply at all, and a supply that is not a battery: not available
mkdir -p "$root"
eq "$(run get)" '{"available":false}'
usb=$root/sys/class/power_supply/usb
mkdir -p "$usb"; echo USB > "$usb/type"; echo 100 > "$usb/capacity"
eq "$(run get)" '{"available":false}'

# a battery supply with every field: microvolts and deci-degrees are scaled
bat=$root/sys/class/power_supply/battery
mkdir -p "$bat"
printf 'Battery\n' > "$bat/type"
echo 42 > "$bat/capacity"; echo Discharging > "$bat/status"
echo 3900000 > "$bat/voltage_now"; echo 250 > "$bat/temp"
eq "$(run get)" '{"available":true,"percent":42,"status":"Discharging","voltage_v":3.900,"temp_c":25.0}'

# current, computed power (current x voltage) and design capacity join when the supply reports them
echo -500000 > "$bat/current_now"; echo 3080000 > "$bat/charge_full_design"
eq "$(run get)" '{"available":true,"percent":42,"status":"Discharging","voltage_v":3.900,"current_ma":-500,"power_w":-1.950,"design_mah":3080,"temp_c":25.0}'
echo 1500000 > "$bat/current_now"
eq "$(run get)" '{"available":true,"percent":42,"status":"Discharging","voltage_v":3.900,"current_ma":1500,"power_w":5.850,"design_mah":3080,"temp_c":25.0}'
rm "$bat/current_now" "$bat/charge_full_design"

# the first Battery supply wins over a later one
other=$root/sys/class/power_supply/zz-battery
mkdir -p "$other"; echo Battery > "$other/type"; echo 99 > "$other/capacity"
eq "$(run get)" '{"available":true,"percent":42,"status":"Discharging","voltage_v":3.900,"temp_c":25.0}'

# absent fields are omitted, not invented
rm "$bat/voltage_now" "$bat/temp"
eq "$(run get)" '{"available":true,"percent":42,"status":"Discharging"}'
echo 'Not charging' > "$bat/status"; echo 100 > "$bat/capacity"
eq "$(run get)" '{"available":true,"percent":100,"status":"Not charging"}'

# unparseable fields are omitted too, and the supply itself still counts
for f in capacity voltage_now temp; do echo junk > "$bat/$f"; done
echo Unknown > "$bat/status"
eq "$(run get)" '{"available":true}'
echo 101 > "$bat/capacity"
eq "$(run get)" '{"available":true}'
echo -55 > "$bat/temp"; echo 4050123 > "$bat/voltage_now"
eq "$(run get)" '{"available":true,"voltage_v":4.050,"temp_c":-5.5}'
echo Full > "$bat/status"; echo Charging > "$bat/../usb/status"
eq "$(run get)" '{"available":true,"status":"Full","voltage_v":4.050,"temp_c":-5.5}'

# read-only: anything but get is usage, and set changes nothing
eq "$(run set saver on)" '{"error":"usage: get"}'
eq "$(run)" '{"error":"usage: get"}'
eq "$(run nonsense)" '{"error":"usage: get"}'

# installed path and mode (the binary is a stand-in: only the staging is checked); install needs GNU
# realpath -m, so on a host without it (macOS) the staging is noted, not faked: CI is GNU/Linux.
stage=$tmp/stage; mkdir -p "$tmp/build"; : > "$tmp/build/omamobile-settings"
if realpath -m "$stage" >/dev/null 2>&1; then
  OMAMOBILE_SETTINGS_BUILD_DIR=$tmp/build "$src/install" "$stage"
  [[ -f $stage/usr/lib/omamobile-settings/backends/battery.sh ]] || { echo "FAIL: install stages battery.sh" >&2; exit 1; }
  eq "$(stat -c %a "$stage/usr/lib/omamobile-settings/backends/battery.sh")" 755
else
  echo "note: install staging not checked on this host (no GNU realpath -m)"
fi
echo "battery backend: ok"
