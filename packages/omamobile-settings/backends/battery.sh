#!/bin/bash
# SPDX-License-Identifier: MIT
# Battery level for the Settings app's Battery page. Prints one line of JSON.
#   battery.sh get   {"available":true,"percent":42,"status":"Discharging","voltage_v":3.900,"temp_c":25.0}
#                     (any of percent/status/voltage_v/temp_c is left out when the supply does not report it),
#                     or {"available":false} when no supply has type=Battery
# Read-only: this script writes nothing. A field whose file holds anything other than a plain
# number (voltage_now in microvolts, temp in deci-degrees) is left out, as charge.sh leaves
# out a limit it cannot read, rather than failing the whole answer.
# The test runs a copy of this script with `fake` set to a scratch root holding a fake sysfs:
# the supplies are read there. Nothing in the environment sets it.
set -euo pipefail
set +x
verb=${1:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
fake=''
[[ -z $fake || -d $fake ]] || fail "cannot read the test root"
root=$fake/sys/class/power_supply

# Trim only the ends: a status such as "Not charging" keeps its space.
read_trim() {
  local v; v=$(tr -d '\r\n' < "$1" 2>/dev/null)
  v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
  printf '%s' "$v"
}

battery_dir=''
for d in "$root"/*/; do
  [[ -d $d && -r $d/type ]] || continue
  [[ $(read_trim "$d/type") == Battery ]] || continue
  battery_dir=$d
  break
done

get() {
  [[ -n $battery_dir ]] || { printf '{"available":false}\n'; return; }
  local out='{"available":true' v
  if [[ -r $battery_dir/capacity ]]; then
    v=$(read_trim "$battery_dir/capacity")
    if [[ $v =~ ^[0-9]{1,3}$ ]] && (( 10#$v <= 100 )); then out+=",\"percent\":$((10#$v))"; fi
  fi
  if [[ -r $battery_dir/status ]]; then
    v=$(read_trim "$battery_dir/status")
    case $v in Charging|Discharging|Full|'Not charging') out+=",\"status\":\"$v\"" ;; esac
  fi
  if [[ -r $battery_dir/voltage_now ]]; then
    v=$(read_trim "$battery_dir/voltage_now")
    if [[ $v =~ ^[0-9]+$ ]]; then
      local mv=$((10#$v / 1000))
      out+=$(printf ',"voltage_v":%d.%03d' $((mv / 1000)) $((mv % 1000)))
    fi
  fi
  if [[ -r $battery_dir/temp ]]; then
    v=$(read_trim "$battery_dir/temp")
    if [[ $v =~ ^-?[0-9]+$ ]]; then
      local sign='' a=${v#-}
      [[ $v == -* ]] && sign='-'
      a=$((10#$a))
      out+=$(printf ',"temp_c":%s%d.%d' "$sign" $((a / 10)) $((a % 10)))
    fi
  fi
  printf '%s}\n' "$out"
}

case $verb in
get) get ;;
*) fail "usage: get" ;;
esac
