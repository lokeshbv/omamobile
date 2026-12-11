#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/usb.sh against a scratch root (a copy of the script with `fake` set) holding a
# fake configfs gadget, and a stand-in systemctl that runs the device package's real
# omamobile-usb-mode helper in that root: no real gadget, service or network is touched.
# The stand-in systemctl also plays the kernel: it rewrites the fake UDC state file the
# way a bind/unbind would (configured / not attached).
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
helper=$src/../omamobile-device-tissot/bin/omamobile-usb-mode
[[ -x $helper ]] || { echo "FAIL: device helper not found at $helper" >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
bin=$tmp/bin; root=$tmp/root
mkdir -p "$bin"
g1=$root/sys/kernel/config/usb_gadget/g1

sed "s|^fake=.*|fake=$root|" "$src/backends/usb.sh" > "$tmp/usb.sh"
grep -q "^fake=$root" "$tmp/usb.sh"

cat > "$bin/systemctl" <<EOT
#!/bin/bash
printf 'systemctl %s\n' "\$*" >> "$tmp/systemctl.log"
if [[ \${1:-} == start ]]; then
  [[ ! -e "$tmp/systemctl.fail" ]] || exit 1
  unit=\${3:-}
  mode=\${unit#omamobile-usb-mode@}; mode=\${mode%.service}
  [[ \$mode != \$unit ]] || exit 1
  OMAMOBILE_USB_ROOT=$root bash $helper set "\$mode" >/dev/null || exit 1
  # the kernel's half of a bind/unbind, mirrored in the fake UDC state
  if [[ -s $root/sys/kernel/config/usb_gadget/g1/UDC && -n \$(tr -d ' \t\r\n' < $root/sys/kernel/config/usb_gadget/g1/UDC) ]]; then
    echo configured > $root/sys/class/udc/7000000.usb/state
  else
    echo "not attached" > $root/sys/class/udc/7000000.usb/state
  fi
  exit 0
fi
exit 1
EOT
chmod +x "$bin/systemctl"

mkdir -p "$g1/functions/ncm.usb0" "$g1/functions/acm.GS0" "$g1/configs/c.1" \
  "$root/sys/class/udc/7000000.usb" "$root/etc/systemd/network"
ln -s "$g1/functions/ncm.usb0" "$g1/configs/c.1/ncm.usb0"
ln -s "$g1/functions/acm.GS0" "$g1/configs/c.1/acm.GS0"
printf '7000000.usb\n' > "$g1/UDC"
printf 'configured\n' > "$root/sys/class/udc/7000000.usb/state"

run() { PATH="$bin:$PATH" bash "$tmp/usb.sh" "$@" || true; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }
get_json() { printf '{"available":true,"mode":"%s","connected":%s,"udc_state":"%s","adbd":false}' "$1" "$2" "$3"; }

# no gadget: unavailable, and set refuses without starting anything
rootless=$tmp/unavailable
sed "s|^fake=.*|fake=$rootless|" "$src/backends/usb.sh" > "$tmp/usb-unavailable.sh"
mkdir -p "$rootless"
eq "$(PATH="$bin:$PATH" bash "$tmp/usb-unavailable.sh" get)" '{"available":false,"mode":"","connected":false,"udc_state":"","adbd":false}'
eq "$(PATH="$bin:$PATH" bash "$tmp/usb-unavailable.sh" set mode charging)" '{"error":"USB is unavailable on this phone"}'

# get: the initramfs default wiring, and get changes nothing (the probe)
before=$(cd "$root" && find . -type f -o -type l | sort | xargs -I{} sh -c 'printf "%s=" "{}"; cat "{}" 2>/dev/null; readlink "{}" 2>/dev/null; echo' | md5sum 2>/dev/null || true)
eq "$(run get)" "$(get_json ncm-acm true configured)"
after=$(cd "$root" && find . -type f -o -type l | sort | xargs -I{} sh -c 'printf "%s=" "{}"; cat "{}" 2>/dev/null; readlink "{}" 2>/dev/null; echo' | md5sum 2>/dev/null || true)
[[ $before == "$after" ]] || { echo "FAIL: get changed the fake gadget" >&2; exit 1; }

# set: the exact unit is started and the helper behind it rewires the fake gadget
: > "$tmp/systemctl.log"
eq "$(run set mode charging)" "$(get_json charging false "not attached")"
grep -Fxq 'systemctl start --no-ask-password omamobile-usb-mode@charging.service' "$tmp/systemctl.log" ||
  { echo "FAIL: usb.sh did not start omamobile-usb-mode@charging.service" >&2; exit 1; }
[[ -z $(tr -d ' \t\r\n' < "$g1/UDC") ]] || { echo "FAIL: charging left the gadget bound" >&2; exit 1; }
eq "$(run set mode ncm-acm)" "$(get_json ncm-acm true configured)"
eq "$(run set mode ncm)" "$(get_json ncm true configured)"
[[ ! -L $g1/configs/c.1/acm.GS0 && -L $g1/configs/c.1/ncm.usb0 ]] || { echo "FAIL: ncm kept the ACM link" >&2; exit 1; }
eq "$(run set mode tether)" "$(get_json tether true configured)"
[[ -f $root/etc/systemd/network/15-usb-tether.network ]] || { echo "FAIL: tether wrote no drop-in" >&2; exit 1; }
eq "$(run set mode ncm-acm)" "$(get_json ncm-acm true configured)"
[[ ! -e $root/etc/systemd/network/15-usb-tether.network ]] || { echo "FAIL: leaving tether kept the drop-in" >&2; exit 1; }

# bad values and keys change nothing; adb is refused, never faked
eq "$(run set mode bogus)" '{"error":"bad value"}'
eq "$(run set mode '')" '{"error":"bad value"}'
eq "$(run set foo ncm)" '{"error":"unknown key"}'
eq "$(run set adb on)" '{"error":"USB debugging is unavailable on this phone"}'
eq "$(run set adb maybe)" '{"error":"bad value"}'
eq "$(run nonsense)" '{"error":"usage: get|set mode <mode>|set adb on|off"}'
eq "$(run get)" "$(get_json ncm-acm true configured)"

touch "$tmp/systemctl.fail"
eq "$(run set mode charging)" '{"error":"could not change the USB mode"}'
rm "$tmp/systemctl.fail"
eq "$(run get)" "$(get_json ncm-acm true configured)"

# the unit the backend starts, and the polkit rule behind it, live in the device package
grep -qF 'systemctl start --no-ask-password "omamobile-usb-mode@$value.service"' "$src/backends/usb.sh" ||
  { echo "FAIL: usb.sh starts the unit without asking" >&2; exit 1; }
grep -qF '/^omamobile-usb-mode@(charging|ncm-acm|ncm|tether)\.service$/' \
  "$src/../omamobile-device-tissot/vendor/polkit/52-omamobile-usb-mode.rules" ||
  { echo "FAIL: polkit: the four usb-mode units" >&2; exit 1; }

# installed paths and modes; install needs GNU realpath -m (noted, not faked, without it)
stage=$tmp/stage; mkdir -p "$tmp/build"; : > "$tmp/build/omamobile-settings"
if realpath -m "$stage" >/dev/null 2>&1; then
  PATH="$bin:$PATH" OMAMOBILE_SETTINGS_BUILD_DIR=$tmp/build sh "$src/install" "$stage"
  while read -r mode f; do
    [[ -f $stage/$f ]] || { echo "FAIL: install stages $f" >&2; exit 1; }
    eq "$(stat -c %a "$stage/$f")" "$mode"
  done <<'EOT'
755 usr/lib/omamobile-settings/backends/usb.sh
EOT
else
  echo "note: install staging not checked on this host (no GNU realpath -m)"
fi
echo "usb backend: ok"
