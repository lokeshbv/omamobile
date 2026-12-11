#!/bin/bash
# SPDX-License-Identifier: MIT
# USB mode for the Settings app's USB page ("Use USB for"). Prints one line of JSON.
#   usb.sh get            {"available":true,"mode":"ncm-acm","connected":true,"udc_state":"configured","adbd":false}
#   usb.sh set mode TOKEN starts omamobile-usb-mode@TOKEN.service, then prints the get answer
#                         (charging|ncm-acm|ncm|tether; the gadget rewiring and the save to
#                         /etc/omamobile/usb-mode run as root in the device package's
#                         omamobile-usb-mode helper, through polkit rule 52)
#   usb.sh set adb on|off always refused: no adbd daemon exists on the phone (android-tools
#                         ships the adb client only), so USB debugging is reported, never faked
# "mode" is read back from the configfs gadget the initramfs creates (g1: UDC bound or not,
# the function links in configs/c.1, and the tether drop-in networkd applies), the same
# detection the helper's `get` does -- this script writes nothing itself. Available only
# where that gadget exists; anywhere else {"available":false,...} and set changes nothing.
# `get` is the startup probe: cheap and side-effect free.
# The test runs a copy of this script with `fake` set to a scratch root holding a fake
# gadget tree, and a stand-in systemctl that runs the real helper in that root. Nothing
# in the environment sets `fake`.
set -euo pipefail
set +x
verb=${1:-}; key=${2:-}; value=${3:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
fake=''
[[ -z $fake || -d $fake ]] || fail "cannot read the test root"
gadget=$fake/sys/kernel/config/usb_gadget/g1
cfg=$gadget/configs/c.1
tether_file=$fake/etc/systemd/network/15-usb-tether.network

read_trim() {
  # Trim only the ends: a UDC state such as "not attached" keeps its space.
  local v=''
  [[ -r $1 ]] && v=$(tr -d '\r\n' < "$1" 2>/dev/null)
  v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
  printf '%s' "$v"
}
live_mode() {
  local udc ncm=false acm=false
  udc=$(read_trim "$gadget/UDC")
  if [[ -z $udc ]]; then echo charging; return; fi
  [[ -L $cfg/ncm.usb0 ]] && ncm=true
  [[ -L $cfg/acm.GS0 ]] && acm=true
  if [[ -e $tether_file ]]; then echo tether; return; fi
  if $ncm && $acm; then echo ncm-acm; return; fi
  if $ncm; then echo ncm; return; fi
  echo ncm-acm
}

get() {
  local available=true connected=false mode='' udc_state='' adbd=false d
  command -v adbd >/dev/null 2>&1 && adbd=true
  if [[ -d $gadget ]]; then
    mode=$(live_mode)
    [[ -n $(read_trim "$gadget/UDC") ]] && connected=true
    for d in "$fake"/sys/class/udc/*/; do
      [[ -d $d ]] || continue
      udc_state=$(read_trim "$d/state")
      break
    done
  else
    available=false
  fi
  printf '{"available":%s,"mode":"%s","connected":%s,"udc_state":"%s","adbd":%s}\n' \
    "$available" "$mode" "$connected" "$udc_state" "$adbd"
}

case $verb in
get) get ;;
set)
  case $key in
  mode)
    case $value in charging|ncm-acm|ncm|tether) ;; *) fail "bad value" ;; esac
    [[ -d $gadget ]] || fail "USB is unavailable on this phone"
    systemctl start --no-ask-password "omamobile-usb-mode@$value.service" >/dev/null 2>&1 || fail "could not change the USB mode"
    get ;;
  adb)
    case $value in on|off) ;; *) fail "bad value" ;; esac
    fail "USB debugging is unavailable on this phone" ;;
  *) fail "unknown key" ;;
  esac ;;
*) fail "usage: get|set mode <mode>|set adb on|off" ;;
esac
