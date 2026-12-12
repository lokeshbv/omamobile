#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/lock.sh and libexec/lock-swipe against a stand-in systemctl first on PATH and a
# scratch root holding the lock PAM file and the /etc/omamobile marker: no real lock, PAM
# file or service is touched.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
bin=$tmp/bin; root=$tmp/root
pam=$root/etc/pam.d/omarchy-lock-password
marker=$root/etc/omamobile/swipe-up-unlock
mkdir -p "$bin" "${pam%/*}"
cat > "$pam" <<'EOF'
#%PAM-1.0
auth       required                    pam_faillock.so preauth silent deny=10 unlock_time=120
-auth      [success=2 default=ignore]  pam_systemd_home.so
auth       [success=1 default=bad]     pam_unix.so try_first_pass nullok
auth       [default=die]               pam_faillock.so authfail deny=10 unlock_time=120
auth       optional                    pam_permit.so
auth       required                    pam_env.so
auth       required                    pam_faillock.so authsucc
account    include                     system-local-login
EOF
cp "$pam" "$tmp/pam.orig"

cat > "$bin/systemctl" <<EOT
#!/bin/bash
printf 'systemctl %s\n' "\$*" >> "$tmp/systemctl.log"
if [[ \${1:-} == start ]]; then
  [[ ! -e "$tmp/systemctl.fail" ]] || exit 1
  case \${3:-} in
    omamobile-lock-swipe@on.service) OMAMOBILE_LOCK_ROOT=$root bash "$src/libexec/lock-swipe" on >/dev/null ;;
    omamobile-lock-swipe@off.service) OMAMOBILE_LOCK_ROOT=$root bash "$src/libexec/lock-swipe" off >/dev/null ;;
    *) exit 1 ;;
  esac
  exit \$?
fi
exit 1
EOT
chmod +x "$bin/systemctl"

# The backend copy reads the scratch PAM file and marker instead of the real ones.
backend=$tmp/lock.sh
sed -e "s|^pam=.*|pam=$pam|" -e "s|^marker=.*|marker=$marker|" "$src/backends/lock.sh" > "$backend"
grep -qxF "pam=$pam" "$backend" && grep -qxF "marker=$marker" "$backend"
run() { PATH="$bin:$PATH" bash "$backend" "$@" || true; }
helper() { PATH="$bin:$PATH" OMAMOBILE_LOCK_ROOT=${LOCK_ROOT:-$root} bash "$src/libexec/lock-swipe" "$@"; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }
no() { if "$@" >/dev/null 2>&1; then echo "FAIL: accepted: $*" >&2; exit 1; fi; }

# get with the stock PAM file: available, swipe-up off, no marker
eq "$(run get)" '{"available":true,"swipe_up":false}'
[[ ! -e $marker ]] || { echo "FAIL: a marker appeared" >&2; exit 1; }

# set on: the exact unit is started, and the helper behind it swaps the PAM and writes the marker
: > "$tmp/systemctl.log"
eq "$(run set swipe on)" '{"available":true,"swipe_up":true}'
grep -Fxq 'systemctl start --no-ask-password omamobile-lock-swipe@on.service' "$tmp/systemctl.log" ||
  { echo "FAIL: lock.sh did not start omamobile-lock-swipe@on.service" >&2; exit 1; }
grep -q '^auth[[:space:]]*\[success=1 default=bad\][[:space:]]*pam_permit\.so # omamobile-swipe-unlock$' "$pam" ||
  { echo "FAIL: the auth line is not the swipe-up permit line" >&2; exit 1; }
eq "$(grep -c 'pam_unix' "$pam" || true)" 0
eq "$(grep -c '^account' "$pam")" 1
eq "$(grep -c 'pam_faillock.so preauth' "$pam")" 1
eq "$(cat "$marker")" on
eq "$(stat -c %a "$marker")" 644
eq "$(stat -c %a "$pam")" 644

# on again is idempotent, and the effective state stays on
helper on >/dev/null
eq "$(run get)" '{"available":true,"swipe_up":true}'
eq "$(grep -c 'omamobile-swipe-unlock' "$pam")" 1

# set off: the marker goes and the PAM file is the stock one again, byte for byte
eq "$(run set swipe off)" '{"available":true,"swipe_up":false}'
grep -Fxq 'systemctl start --no-ask-password omamobile-lock-swipe@off.service' "$tmp/systemctl.log" ||
  { echo "FAIL: lock.sh did not start omamobile-lock-swipe@off.service" >&2; exit 1; }
cmp -s "$pam" "$tmp/pam.orig" || { echo "FAIL: the PAM file was not restored" >&2; exit 1; }
[[ ! -e $marker ]] || { echo "FAIL: the marker survived off" >&2; exit 1; }
helper off >/dev/null
cmp -s "$pam" "$tmp/pam.orig" || { echo "FAIL: off again changed the PAM file" >&2; exit 1; }

# a desync (the marker without the permit line, as an Omarchy update rewriting the PAM
# file would leave) reads as off, and turning on again repairs both
printf 'on\n' > "$marker"
eq "$(run get)" '{"available":true,"swipe_up":false}'
eq "$(run set swipe on)" '{"available":true,"swipe_up":true}'
eq "$(run set swipe off)" '{"available":true,"swipe_up":false}'

eq "$(run set swipe maybe)" '{"error":"bad value"}'
eq "$(run set foo on)" '{"error":"unknown key"}'
eq "$(run nonsense)" '{"error":"usage: get|set swipe on|off"}'
touch "$tmp/systemctl.fail"
eq "$(run set swipe on)" '{"error":"could not change swipe-up unlock"}'
rm "$tmp/systemctl.fail"

# no lock PAM file: unavailable, set refuses and starts nothing
mv "$pam" "$tmp/pam.bak"; : > "$tmp/systemctl.log"
eq "$(run get)" '{"available":false,"swipe_up":false}'
eq "$(run set swipe on)" '{"error":"Lock settings are unavailable on this phone"}'
grep -q 'systemctl start' "$tmp/systemctl.log" && { echo "FAIL: a unit was started with no PAM file" >&2; exit 1; } || true
mv "$tmp/pam.bak" "$pam"

# the root helper: bad tokens change nothing, a relative root is refused
for bad in '' maybe ON 'on;x' 'on off'; do no helper $bad; done
cmp -s "$pam" "$tmp/pam.orig" || { echo "FAIL: a bad token changed the PAM file" >&2; exit 1; }
OMAMOBILE_LOCK_ROOT=relative PATH="$bin:$PATH" bash "$src/libexec/lock-swipe" on >/dev/null 2>&1 &&
  { echo "FAIL: relative root accepted" >&2; exit 1; } || true
# a PAM file this helper does not understand is refused either way, marker included
printf '#%%PAM-1.0\nauth       required                    pam_deny.so\naccount    include                     system-local-login\n' > "$pam"
printf 'on\n' > "$marker"
no helper on; no helper off
[[ -e $marker ]] || { echo "FAIL: a refused off removed the marker" >&2; exit 1; }
grep -q pam_deny "$pam" || { echo "FAIL: a refused token changed the PAM file" >&2; exit 1; }
cp "$tmp/pam.orig" "$pam"; rm -f "$marker"

# the polkit rule and the unit
v=$src/vendor
grep -qF '/^omamobile-lock-swipe@(on|off)\.service$/' "$v/polkit/53-omamobile-lock-swipe.rules" &&
  grep -qF 'action.lookup("verb") == "start"' "$v/polkit/53-omamobile-lock-swipe.rules" &&
  grep -qF 'subject.local && subject.active' "$v/polkit/53-omamobile-lock-swipe.rules" ||
  { echo "FAIL: polkit: the two lock-swipe units, start only" >&2; exit 1; }
u=$v/systemd/system/omamobile-lock-swipe@.service
grep -qx 'ExecStart=/usr/lib/omamobile-settings/lock-swipe %i' "$u" && grep -qx 'Type=oneshot' "$u" &&
  grep -qx 'StartLimitIntervalSec=0' "$u" && ! grep -q '^\[Install\]' "$u" ||
  { echo "FAIL: unit: oneshot helper with the instance, no start limit, not enabled" >&2; exit 1; }
grep -q 'systemctl start --no-ask-password "omamobile-lock-swipe@$value.service"' "$src/backends/lock.sh" ||
  { echo "FAIL: lock.sh starts the unit without asking" >&2; exit 1; }

# installed paths and modes; install needs GNU realpath -m (noted, not faked, without it)
stage=$tmp/stage; mkdir -p "$tmp/build"; : > "$tmp/build/omamobile-settings"
if realpath -m "$stage" >/dev/null 2>&1; then
  OMAMOBILE_SETTINGS_BUILD_DIR=$tmp/build "$src/install" "$stage"
  while read -r mode f; do
    [[ -f $stage/$f ]] || { echo "FAIL: install stages $f" >&2; exit 1; }
    eq "$(stat -c %a "$stage/$f")" "$mode"
  done <<'EOT'
755 usr/lib/omamobile-settings/backends/lock.sh
755 usr/lib/omamobile-settings/lock-swipe
644 usr/lib/systemd/system/omamobile-lock-swipe@.service
644 usr/share/polkit-1/rules.d/53-omamobile-lock-swipe.rules
EOT
else
  echo "note: install staging not checked on this host (no GNU realpath -m)"
fi
echo "lock backend: ok"
