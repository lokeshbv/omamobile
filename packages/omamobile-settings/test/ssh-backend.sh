#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/ssh.sh and libexec/ssh-wifi against stand-in ufw/systemctl first on PATH and a fake
# sysfs root for the helper: no real firewall, service or interface is touched.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
bin=$tmp/bin; root=$tmp/root
mkdir -p "$bin" "$root/sys/class/net/wlan0"
state=$tmp/ufw.state; : > "$state"; touch "$tmp/ufw.active"
echo active > "$tmp/sshd.state"

cat > "$bin/ufw" <<EOT
#!/bin/bash
printf 'ufw %s\n' "\$*" >> "$tmp/ufw.log"
if [[ \${1:-} == status ]]; then
  if [[ ! -e "$tmp/ufw.active" ]]; then echo "Status: inactive"; exit 0; fi
  echo "Status: active"; echo; echo "To Action From"
  n=0
  while IFS= read -r l; do
    [[ -n \$l ]] || continue; n=\$((n+1))
    if [[ \${2:-} == numbered ]]; then printf '[ %s] %s\n' "\$n" "\$l"; else echo "\$l"; fi
  done < "$state"
  exit 0
fi
iface=''
prev=''
for a in "\$@"; do [[ \$prev == on ]] && iface=\$a; prev=\$a; done
if [[ \${1:-} == allow ]]; then
  line="22/tcp on \$iface ALLOW IN Anywhere"
  [[ \$* == *comment\ omamobile-wifi-ssh* ]] && line+=" # omamobile-wifi-ssh"
  grep -Fxq "\$line" "$state" || echo "\$line" >> "$state"
  exit 0
fi
if [[ \${1:-} == --force && \${2:-} == delete ]]; then
  if [[ \${3:-} =~ ^[0-9]+\$ ]]; then
    awk -v n="\${3}" 'NR != n' "$state" > "$tmp/ufw.new" && mv "$tmp/ufw.new" "$state"
  else
    while IFS= read -r l; do
      [[ \$l == "22/tcp on \$iface "* ]] || echo "\$l"
    done < "$state" > "$tmp/ufw.new"
    mv "$tmp/ufw.new" "$state"
  fi
  exit 0
fi
exit 1
EOT

cat > "$bin/systemctl" <<EOT
#!/bin/bash
printf 'systemctl %s\n' "\$*" >> "$tmp/systemctl.log"
if [[ \${1:-} == is-active ]]; then cat "$tmp/sshd.state"; exit 0; fi
if [[ \${1:-} == start ]]; then
  [[ ! -e "$tmp/systemctl.fail" ]] || exit 1
  case \${3:-} in
    omamobile-ssh-wifi@on.service) OMAMOBILE_SSH_ROOT=$root bash "$src/libexec/ssh-wifi" on >/dev/null ;;
    omamobile-ssh-wifi@off.service) OMAMOBILE_SSH_ROOT=$root bash "$src/libexec/ssh-wifi" off >/dev/null ;;
    *) exit 1 ;;
  esac
  exit \$?
fi
exit 1
EOT
chmod +x "$bin/ufw" "$bin/systemctl"

run() { PATH="$bin:$PATH" bash "$src/backends/ssh.sh" "$@" || true; }
helper() { PATH="$bin:$PATH" OMAMOBILE_SSH_ROOT=${SSH_ROOT:-$root} bash "$src/libexec/ssh-wifi" "$@"; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }
no() { if "$@" >/dev/null 2>&1; then echo "FAIL: accepted: $*" >&2; exit 1; fi; }

# get: a usb0 rule reads as usb, nothing on a wireless interface yet
echo '22/tcp on usb0 ALLOW IN Anywhere' > "$state"
eq "$(run get)" '{"available":true,"usb":true,"wifi":false,"sshd":"active"}'
echo '22/tcp on wlan0 ALLOW IN Anywhere # omamobile-wifi-ssh' >> "$state"
eq "$(run get)" '{"available":true,"usb":true,"wifi":true,"sshd":"active"}'
echo inactive > "$tmp/sshd.state"
eq "$(run get)" '{"available":true,"usb":true,"wifi":true,"sshd":"inactive"}'
echo unknown > "$tmp/sshd.state"
eq "$(run get)" '{"available":false,"usb":true,"wifi":true,"sshd":"missing"}'
echo active > "$tmp/sshd.state"
# ufw inactive: neither interface reads as on
rm "$tmp/ufw.active"
eq "$(run get)" '{"available":true,"usb":false,"wifi":false,"sshd":"active"}'
touch "$tmp/ufw.active"

# set: the exact unit is started, and the helper behind it does the firewall work
: > "$state"; : > "$tmp/systemctl.log"; : > "$tmp/ufw.log"
eq "$(run set wifi on)" '{"available":true,"usb":false,"wifi":true,"sshd":"active"}'
grep -Fxq 'systemctl start --no-ask-password omamobile-ssh-wifi@on.service' "$tmp/systemctl.log" ||
  { echo "FAIL: ssh.sh did not start omamobile-ssh-wifi@on.service" >&2; exit 1; }
grep -Fxq 'ufw allow in on wlan0 to any port 22 proto tcp comment omamobile-wifi-ssh' "$tmp/ufw.log" ||
  { echo "FAIL: helper did not add the commented wlan0 rule" >&2; exit 1; }
eq "$(run set wifi off)" '{"available":true,"usb":false,"wifi":false,"sshd":"active"}'
grep -Fxq 'systemctl start --no-ask-password omamobile-ssh-wifi@off.service' "$tmp/systemctl.log" ||
  { echo "FAIL: ssh.sh did not start omamobile-ssh-wifi@off.service" >&2; exit 1; }
grep -Fxq 'ufw --force delete allow in on wlan0 to any port 22 proto tcp' "$tmp/ufw.log" ||
  { echo "FAIL: helper did not delete the allow rule" >&2; exit 1; }
eq "$(run set wifi maybe)" '{"error":"bad value"}'
eq "$(run set foo on)" '{"error":"unknown key"}'
eq "$(run nonsense)" '{"error":"usage: get|set wifi on|off"}'
touch "$tmp/systemctl.fail"
eq "$(run set wifi on)" '{"error":"could not change SSH over Wi-Fi"}'
rm "$tmp/systemctl.fail"
echo unknown > "$tmp/sshd.state"; : > "$tmp/systemctl.log"
eq "$(run set wifi on)" '{"error":"SSH is unavailable on this phone"}'
grep -q 'systemctl start' "$tmp/systemctl.log" && { echo "FAIL: a unit was started with no sshd" >&2; exit 1; } || true
echo active > "$tmp/sshd.state"

# the root helper: bad tokens change nothing, a relative root is refused
echo '22/tcp on usb0 ALLOW IN Anywhere' > "$state"
for bad in '' maybe ON 'on;x' 'on off'; do no helper $bad; done
eq "$(cat "$state")" '22/tcp on usb0 ALLOW IN Anywhere'
OMAMOBILE_SSH_ROOT=relative PATH="$bin:$PATH" bash "$src/libexec/ssh-wifi" on >/dev/null 2>&1 &&
  { echo "FAIL: relative root accepted" >&2; exit 1; } || true
# on with wlan0, then off again; the usb0 rule is never the helper's business
helper on >/dev/null
grep -Fxq '22/tcp on wlan0 ALLOW IN Anywhere # omamobile-wifi-ssh' "$state" || { echo "FAIL: helper on" >&2; exit 1; }
helper off >/dev/null
eq "$(cat "$state")" '22/tcp on usb0 ALLOW IN Anywhere'
# a legacy uncommented any-proto rule on wlan0 is swept by number, usb0 left alone
printf '22/tcp on usb0 ALLOW IN Anywhere\n22 on wlan0 ALLOW IN Anywhere\n' > "$state"
helper off >/dev/null
eq "$(cat "$state")" '22/tcp on usb0 ALLOW IN Anywhere'
# no wlan0: the first wireless netdev is used
root2=$tmp/root2; mkdir -p "$root2/sys/class/net/eth0" "$root2/sys/class/net/wlan1/wireless"
SSH_ROOT=$root2 helper on >/dev/null
grep -Fxq '22/tcp on wlan1 ALLOW IN Anywhere # omamobile-wifi-ssh' "$state" || { echo "FAIL: helper picked wlan1" >&2; exit 1; }
SSH_ROOT=$root2 helper off >/dev/null
eq "$(cat "$state")" '22/tcp on usb0 ALLOW IN Anywhere'
# ufw inactive: on is refused
rm "$tmp/ufw.active"; no helper on; touch "$tmp/ufw.active"
eq "$(cat "$state")" '22/tcp on usb0 ALLOW IN Anywhere'

# the polkit rule and the unit
v=$src/vendor
grep -qF '/^omamobile-ssh-wifi@(on|off)\.service$/' "$v/polkit/51-omamobile-ssh-wifi.rules" &&
  grep -qF 'action.lookup("verb") == "start"' "$v/polkit/51-omamobile-ssh-wifi.rules" &&
  grep -qF 'subject.local && subject.active' "$v/polkit/51-omamobile-ssh-wifi.rules" ||
  { echo "FAIL: polkit: the two ssh-wifi units, start only" >&2; exit 1; }
u=$v/systemd/system/omamobile-ssh-wifi@.service
grep -qx 'ExecStart=/usr/lib/omamobile-settings/ssh-wifi %i' "$u" && grep -qx 'Type=oneshot' "$u" &&
  grep -qx 'StartLimitIntervalSec=0' "$u" && ! grep -q '^\[Install\]' "$u" ||
  { echo "FAIL: unit: oneshot helper with the instance, no start limit, not enabled" >&2; exit 1; }
grep -q 'systemctl start --no-ask-password "omamobile-ssh-wifi@$value.service"' "$src/backends/ssh.sh" ||
  { echo "FAIL: ssh.sh starts the unit without asking" >&2; exit 1; }

# installed paths and modes; install needs GNU realpath -m (noted, not faked, without it)
stage=$tmp/stage; mkdir -p "$tmp/build"; : > "$tmp/build/omamobile-settings"
if realpath -m "$stage" >/dev/null 2>&1; then
  OMAMOBILE_SETTINGS_BUILD_DIR=$tmp/build "$src/install" "$stage"
  while read -r mode f; do
    [[ -f $stage/$f ]] || { echo "FAIL: install stages $f" >&2; exit 1; }
    eq "$(stat -c %a "$stage/$f")" "$mode"
  done <<'EOT'
755 usr/lib/omamobile-settings/backends/ssh.sh
755 usr/lib/omamobile-settings/ssh-wifi
644 usr/lib/systemd/system/omamobile-ssh-wifi@.service
644 usr/share/polkit-1/rules.d/51-omamobile-ssh-wifi.rules
EOT
else
  echo "note: install staging not checked on this host (no GNU realpath -m)"
fi
echo "ssh backend: ok"
