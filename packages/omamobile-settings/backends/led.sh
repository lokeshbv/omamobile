#!/bin/bash
# SPDX-License-Identifier: MIT
# Notification LED for the Settings app's Notification light page, over brightnessctl.
#   led.sh get                {"available":true,"brightness":128,"max":255} or {"available":false}
#   led.sh set brightness <0-255>
# Every set answers with the get JSON. The value is validated as plain digits in range first.
# The tests stub brightnessctl on PATH and point LED_DIR at a scratch dir holding a fake node.
set -euo pipefail
set +x
verb=${1:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
led_dir=${LED_DIR:-/sys/class/leds/white:indicator}
dev=white:indicator
command -v brightnessctl >/dev/null 2>&1 || fail "brightnessctl not found"
[[ -d $led_dir && -r $led_dir/brightness && -r $led_dir/max_brightness ]] || { printf '{"available":false}\n'; exit 0; }

get() {
  local b max
  b=$(tr -d '[:space:]' < "$led_dir/brightness" 2>/dev/null || true)
  max=$(tr -d '[:space:]' < "$led_dir/max_brightness" 2>/dev/null || true)
  [[ $b =~ ^[0-9]+$ && $max =~ ^[0-9]+$ ]] || { printf '{"available":false}\n'; return; }
  printf '{"available":true,"brightness":%s,"max":%s}\n' "$((10#$b))" "$((10#$max))"
}

case $verb in
  get) get ;;
  set)
    [[ ${2:-} == brightness ]] || fail "usage: set brightness VALUE"
    v=${3:-}
    max=$(tr -d '[:space:]' < "$led_dir/max_brightness")
    [[ $max =~ ^[0-9]+$ ]] || fail "cannot read LED maximum"
    [[ $v =~ ^[0-9]+$ ]] && (( 10#$v <= 10#$max )) || fail "bad brightness"
    brightnessctl --device="$dev" s "$((10#$v))" >/dev/null 2>&1 || fail "cannot set LED brightness"
    get ;;
  *) fail "usage: get | set brightness VALUE" ;;
esac
