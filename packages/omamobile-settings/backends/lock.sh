#!/bin/bash
# SPDX-License-Identifier: MIT
# Lock screen for the Settings app's Lock page. Prints one line of JSON.
#   lock.sh get             {"available":true,"swipe_up":false}
#   lock.sh set swipe on|off  starts omamobile-lock-swipe@on|off.service, then prints the get answer
# "swipe_up" is the effective state: the marker /etc/omamobile/swipe-up-unlock (which the lock's
# glance view reads) and the lock PAM's permit line are both in place, as the root helper
# libexec/lock-swipe leaves them. With swipe-up on, a swipe up on the lock screen's glance view
# submits to the lock instead of opening the PIN pad, and the lock PAM accepts it (pam_permit
# in place of pam_unix in /etc/pam.d/omarchy-lock-password only; the PIN still guards sudo,
# polkit and SSH). Turning it on takes two taps on the page, as SSH over Wi-Fi does.
# Available only where that PAM file exists: anywhere else {"available":false,...}, and set
# changes nothing. The change itself runs as root in libexec/lock-swipe, through the polkit
# rule 53-omamobile-lock-swipe.rules. Tests put stand-in systemctl first on PATH and a scratch
# root in copies of this script; nothing real is run then.
set -euo pipefail
set +x
verb=${1:-}; key=${2:-}; value=${3:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
pam=/etc/pam.d/omarchy-lock-password
marker=/etc/omamobile/swipe-up-unlock

get() {
  local available=true swipe_up=false
  [[ -f $pam ]] || available=false
  if [[ -e $marker ]] && grep -q 'pam_permit\.so # omamobile-swipe-unlock' "$pam" 2>/dev/null; then
    swipe_up=true
  fi
  printf '{"available":%s,"swipe_up":%s}\n' "$available" "$swipe_up"
}

case $verb in
get) get ;;
set)
  [[ $key == swipe ]] || fail "unknown key"
  case $value in on|off) ;; *) fail "bad value" ;; esac
  [[ -f $pam ]] || fail "Lock settings are unavailable on this phone"
  systemctl start --no-ask-password "omamobile-lock-swipe@$value.service" >/dev/null 2>&1 \
    || fail "could not change swipe-up unlock"
  get ;;
*) fail "usage: get|set swipe on|off" ;;
esac
