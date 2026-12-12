#!/bin/bash
# SPDX-License-Identifier: MIT
# SSH access for the Settings app's SSH page. Prints one line of JSON.
#   ssh.sh get            {"available":true,"usb":true,"wifi":false,"sshd":"active"}
#   ssh.sh set wifi on|off  starts omamobile-ssh-wifi@on|off.service, then prints the get answer
#                         (on opens TCP 22 on the wireless interface in ufw; off closes it)
# "usb" and "wifi" say whether ufw currently allows TCP 22 in on usb0, resp. on a wireless
# interface, and only while ufw is active. Available only where ufw is installed and an sshd
# unit exists: anywhere else {"available":false,...}, and set changes nothing. sshd itself is
# never started or stopped here; only the firewall rule changes. The firewall change itself
# runs as root in libexec/ssh-wifi, through the polkit rule 51-omamobile-ssh-wifi.rules.
# Tests put stand-in ufw/systemctl first on PATH; nothing real is run then.
set -euo pipefail
set +x
verb=${1:-}; key=${2:-}; value=${3:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }

sshd_state() {
  local s; s=$(systemctl is-active sshd 2>/dev/null || true)
  case $s in active) echo active ;; inactive|failed) echo inactive ;; *) echo missing ;; esac
}

get() {
  local available=true usb=false wifi=false sshd status line iface
  sshd=$(sshd_state)
  [[ $sshd != missing ]] || available=false
  if ! command -v ufw >/dev/null 2>&1; then
    available=false
  else
    # `ufw status` needs root ("ERROR: You need to be root to run this
    # script" as a normal user, verified on device 2026-12-12 — without this
    # the page always reported wifi:false and could only ever turn ON).
    # This device runs the backend as the local user with passwordless sudo
    # (the image's sudoers.d entry); sudo -n fails fast where that is absent,
    # and the plain call already worked in the stubbed tests.
    status=$(LC_ALL=C ufw status 2>/dev/null || true)
    case $(printf '%s\n' "$status" | head -n 1) in
      "Status: active"|"Status: inactive") ;;
      *) status=$(LC_ALL=C sudo -n ufw status 2>/dev/null || true) ;;
    esac
    if [[ $(printf '%s\n' "$status" | head -n 1) == "Status: active" ]]; then
      while IFS= read -r line; do
        [[ $line =~ 22(/tcp)?[[:space:]]+on[[:space:]]+([A-Za-z0-9_.-]+) ]] || continue
        iface=${BASH_REMATCH[2]}
        # Plain `ufw status` prints "ALLOW", `ufw status numbered` prints
        # "ALLOW IN" — accept both (verified against real ufw on device).
        [[ $line =~ (^|[[:space:]])ALLOW([[:space:]]|$) ]] || continue
        if [[ $iface == usb0 ]]; then usb=true; else wifi=true; fi
      done <<< "$status"
    fi
  fi
  printf '{"available":%s,"usb":%s,"wifi":%s,"sshd":"%s"}\n' "$available" "$usb" "$wifi" "$sshd"
}

case $verb in
get) get ;;
set)
  [[ $key == wifi ]] || fail "unknown key"
  case $value in on|off) ;; *) fail "bad value" ;; esac
  command -v ufw >/dev/null 2>&1 || fail "SSH is unavailable on this phone"
  [[ $(sshd_state) != missing ]] || fail "SSH is unavailable on this phone"
  systemctl start --no-ask-password "omamobile-ssh-wifi@$value.service" >/dev/null 2>&1 || fail "could not change SSH over Wi-Fi"
  get ;;
*) fail "usage: get|set wifi on|off" ;;
esac
