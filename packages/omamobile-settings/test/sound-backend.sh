#!/bin/bash
# SPDX-License-Identifier: MIT
# backends/sound.sh against a stub pactl on PATH recording its calls: nothing reaches a real server.
set -euo pipefail
src=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"
calls=$tmp/calls; : > "$calls"
failmode=$tmp/failmode; echo 0 > "$failmode"
cat > "$tmp/bin/pactl" <<'EOS'
#!/bin/bash
echo "$@" >> "__CALLS__"
[[ $(cat "__FAILMODE__") == 1 ]] && exit 1
case "$*" in
  "get-sink-volume @DEFAULT_SINK@") echo "Volume: front-left: 16383 /  25% / -36.13 dB,   front-right: 16383 /  25% / -36.13 dB" ;;
  "get-source-volume @DEFAULT_SOURCE@") echo "Volume: front-left: 65536 / 100% / 0.00 dB" ;;
  "get-sink-mute @DEFAULT_SINK@") echo "Mute: no" ;;
  "get-default-sink") echo "alsa_output.fake.HiFi__Speaker__sink" ;;
  "list sink-inputs") printf 'Sink Input #7\n\tVolume: front-left: 52428 /  80%% / -5.81 dB\n\t\tproperties:\n\t\tapplication.name = "Fake Player"\nSink Input #9\n\tVolume: front-left: 32768 /  50%% / -18.06 dB\n\t\tproperties:\n\t\tapplication.name = "Other App"\n' ;;
  set-*) : ;;
  *) echo "stub pactl: unhandled: $*" >&2; exit 1 ;;
esac
EOS
sed -i "s|__CALLS__|$calls|; s|__FAILMODE__|$failmode|" "$tmp/bin/pactl"
chmod +x "$tmp/bin/pactl"
run() { PATH="$tmp/bin:$PATH" XDG_RUNTIME_DIR=$tmp bash "$src/backends/sound.sh" "$@" || true; }
eq() { [[ $1 == "$2" ]] || { echo "FAIL: got $1, want $2" >&2; exit 1; }; }
has() { grep -qF "$2" "$calls" || { echo "FAIL: pactl calls missing [$2]; got:" >&2; cat "$calls" >&2; exit 1; }; }

eq "$(run get)" '{"available":true,"volume":25,"muted":false,"mic_volume":100,"sink":"alsa_output.fake.HiFi__Speaker__sink","apps":[{"id":7,"name":"Fake Player","volume":80},{"id":9,"name":"Other App","volume":50}]}'

eq "$(run set volume 50 | head -1)" '{"available":true,"volume":25,"muted":false,"mic_volume":100,"sink":"alsa_output.fake.HiFi__Speaker__sink","apps":[{"id":7,"name":"Fake Player","volume":80},{"id":9,"name":"Other App","volume":50}]}'
has x "set-sink-volume @DEFAULT_SINK@ 50%"
run set mute on >/dev/null; has x "set-sink-mute @DEFAULT_SINK@ 1"
run set mute off >/dev/null; has x "set-sink-mute @DEFAULT_SINK@ 0"
run set mic-volume 75 >/dev/null; has x "set-source-volume @DEFAULT_SOURCE@ 75%"
run set app-volume 7 33 >/dev/null; has x "set-sink-input-volume 7 33%"

# bad values never reach pactl
n=$(grep -c "set-sink-volume" "$calls")
eq "$(run set volume abc)" '{"error":"bad volume"}'
eq "$(run set volume 151)" '{"error":"bad volume"}'
eq "$(run set app-volume x 40)" '{"error":"bad stream id"}'
eq "$(run set mute sideways)" '{"error":"usage: set mute on|off"}'
eq "$n" "$(grep -c "set-sink-volume" "$calls")"
eq "$(run)" '{"error":"usage: get | set ..."}'

# server unreachable: not available, not an error
echo 1 > "$failmode"
eq "$(run get)" '{"available":false}'
echo "sound backend: ok"
