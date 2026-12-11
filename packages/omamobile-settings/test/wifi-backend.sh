#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/wifi.sh against a stand-in nmcli first on PATH: no real radio, scan or
# connection is touched. The fake keeps its networks as plain tab-separated rows
# (ssid, signal, security) and renders nmcli -t output (escaping ':' and '\')
# with the connected SSID from a state file, like the real tool.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
bin=$tmp/bin; mkdir -p "$bin"
printf 'Home\t80\tWPA2\nHome\t40\tWPA2\nCafe\t55\t--\nBoom "Box"\t70\tWPA2\nHome:Net\t65\tWPA2\nWeak\t10\t--\n' > "$tmp/networks"
printf 'Home\nHome:Net\n' > "$tmp/saved"
echo enabled > "$tmp/radio"; echo 'Home' > "$tmp/connected"; : > "$tmp/nmcli.log"

cat > "$bin/nmcli" <<EOT
#!/bin/bash
printf 'nmcli %s\n' "\$*" >> "$tmp/nmcli.log"
[[ ! -e "$tmp/nmcli.fail" ]] || exit 1
esc() { local s=\$1; s=\${s//\\\\/\\\\\\\\}; s=\${s//:/\\\\:}; printf '%s' "\$s"; }
if [[ \$1 == radio && \$2 == wifi && \$# == 2 ]]; then cat "$tmp/radio"; exit 0; fi
if [[ \$1 == radio && \$2 == wifi ]]; then if [[ \$3 == on ]]; then echo enabled > "$tmp/radio"; else echo disabled > "$tmp/radio"; fi; exit 0; fi
if [[ \$* == *"connection show"* ]]; then
  while IFS=\$'\t' read -r n; do [[ -n \$n ]] || continue; printf '%s:802-11-wireless\n' "\$(esc "\$n")"; done < "$tmp/saved"
  exit 0
fi
if [[ \$* == *"device wifi list"* ]]; then
  conn=\$(cat "$tmp/connected" 2>/dev/null)
  while IFS=\$'\t' read -r ssid sig sec; do
    [[ -n \$ssid ]] || continue
    if [[ \$ssid == "\$conn" ]]; then printf '*:%s:%s:%s\n' "\$(esc "\$ssid")" "\$sig" "\$sec"
    else printf ':%s:%s:%s\n' "\$(esc "\$ssid")" "\$sig" "\$sec"; fi
  done < "$tmp/networks"
  exit 0
fi
if [[ \$1 == device && \$2 == wifi && \$3 == connect ]]; then
  [[ ! -e "$tmp/connect.fail" ]] || exit 1
  printf '%s' "\${4:-}" > "$tmp/connected"; exit 0
fi
if [[ \$1 == connection && \$2 == down ]]; then : > "$tmp/connected"; exit 0; fi
exit 1
EOT
chmod +x "$bin/nmcli"

run() { PATH="$bin:$PATH" bash "$src/backends/wifi.sh" "$@" || true; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }

# get: deduplicated by SSID (strongest Home kept), connected first, then by signal;
# a quote and a colon in SSIDs survive JSON and -t escaping
eq "$(run get)" '{"available":true,"radio_on":true,"connected":{"ssid":"Home","signal":80},"networks":[{"token":"n0","ssid":"Home","signal":80,"secure":true,"known":true,"connected":true},{"token":"n1","ssid":"Boom \"Box\"","signal":70,"secure":true,"known":false,"connected":false},{"token":"n2","ssid":"Home:Net","signal":65,"secure":true,"known":true,"connected":false},{"token":"n3","ssid":"Cafe","signal":55,"secure":false,"known":false,"connected":false},{"token":"n4","ssid":"Weak","signal":10,"secure":false,"known":false,"connected":false}]}'

# refresh asks for a scan (no --rescan no); get does not, so the startup probe stays fast
run refresh >/dev/null
grep -Fxq 'nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list' "$tmp/nmcli.log" ||
  { echo "FAIL: refresh did not scan" >&2; exit 1; }
run get >/dev/null
grep -Fxq 'nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no' "$tmp/nmcli.log" ||
  { echo "FAIL: get rescanned" >&2; exit 1; }

# radio off: available, no networks, and connect is refused
run set radio off >/dev/null
eq "$(run get)" '{"available":true,"radio_on":false,"connected":null,"networks":[]}'
eq "$(run set connect n3)" '{"error":"Wi-Fi is off"}'
run set radio on >/dev/null

# disconnect: the connected SSID is resolved inside the backend, nothing takes a name
eq "$(run set disconnect)" '{"available":true,"radio_on":true,"connected":null,"networks":[{"token":"n0","ssid":"Home","signal":80,"secure":true,"known":true,"connected":false},{"token":"n1","ssid":"Boom \"Box\"","signal":70,"secure":true,"known":false,"connected":false},{"token":"n2","ssid":"Home:Net","signal":65,"secure":true,"known":true,"connected":false},{"token":"n3","ssid":"Cafe","signal":55,"secure":false,"known":false,"connected":false},{"token":"n4","ssid":"Weak","signal":10,"secure":false,"known":false,"connected":false}]}'
grep -Fxq 'nmcli connection down Home' "$tmp/nmcli.log" ||
  { echo "FAIL: disconnect did not bring Home down" >&2; exit 1; }

# connect by token: a saved secured network and an open one go through; the resolved
# SSID (with its colon) is what nmcli is given, never anything from the caller
eq "$(run set connect n2)" '{"available":true,"radio_on":true,"connected":{"ssid":"Home:Net","signal":65},"networks":[{"token":"n0","ssid":"Home:Net","signal":65,"secure":true,"known":true,"connected":true},{"token":"n1","ssid":"Home","signal":80,"secure":true,"known":true,"connected":false},{"token":"n2","ssid":"Boom \"Box\"","signal":70,"secure":true,"known":false,"connected":false},{"token":"n3","ssid":"Cafe","signal":55,"secure":false,"known":false,"connected":false},{"token":"n4","ssid":"Weak","signal":10,"secure":false,"known":false,"connected":false}]}'
grep -Fxq 'nmcli device wifi connect Home:Net' "$tmp/nmcli.log" ||
  { echo "FAIL: connect did not resolve n2 to Home:Net" >&2; exit 1; }
run set disconnect >/dev/null
run set connect n3 >/dev/null
grep -Fxq 'nmcli device wifi connect Cafe' "$tmp/nmcli.log" ||
  { echo "FAIL: open connect did not resolve n3 to Cafe" >&2; exit 1; }

# a secured network with no saved profile is refused honestly: no password in argv, ever
run set disconnect >/dev/null
eq "$(run set connect n1)" '{"error":"That network needs a password, which cannot be sent safely from Settings. Enter it in the quick-settings Wi-Fi panel."}'

# bad tokens and keys change nothing
eq "$(run set connect x1)" '{"error":"bad token"}'
eq "$(run set connect n99)" '{"error":"network not found"}'
eq "$(run set connect 'Home:Net')" '{"error":"bad token"}'
eq "$(run set radio maybe)" '{"error":"bad value"}'
eq "$(run set foo bar)" '{"error":"unknown key"}'
eq "$(run nonsense)" '{"error":"usage: get|refresh|set radio on|off|set connect TOKEN|set disconnect"}'
touch "$tmp/connect.fail"; run set disconnect >/dev/null
eq "$(run set connect n3)" '{"error":"could not connect to that network"}'
rm "$tmp/connect.fail"

# nmcli missing or NetworkManager not answering: unavailable, and set refuses
mkdir -p "$tmp/emptybin"
eq "$(PATH="$tmp/emptybin" /bin/bash "$src/backends/wifi.sh" get)" '{"available":false,"radio_on":false,"connected":null,"networks":[]}'
eq "$(PATH="$tmp/emptybin" /bin/bash "$src/backends/wifi.sh" set radio off)" '{"error":"Wi-Fi is unavailable on this phone"}'
touch "$tmp/nmcli.fail"
eq "$(run get)" '{"available":false,"radio_on":false,"connected":null,"networks":[]}'
rm "$tmp/nmcli.fail"

# installed path and mode; install needs GNU realpath -m (noted, not faked, without it)
stage=$tmp/stage; mkdir -p "$tmp/build"; : > "$tmp/build/omamobile-settings"
if realpath -m "$stage" >/dev/null 2>&1; then
  OMAMOBILE_SETTINGS_BUILD_DIR=$tmp/build "$src/install" "$stage"
  [[ -f $stage/usr/lib/omamobile-settings/backends/wifi.sh ]] || { echo "FAIL: install stages wifi.sh" >&2; exit 1; }
  eq "$(stat -c %a "$stage/usr/lib/omamobile-settings/backends/wifi.sh")" 755
else
  echo "note: install staging not checked on this host (no GNU realpath -m)"
fi
echo "wifi backend: ok"
