#!/bin/bash
# SPDX-License-Identifier: MIT
# Sound for the Settings app's Sound page, over the session PipeWire/Pulse server (pactl).
#   sound.sh get                          {"available":true,"volume":25,"muted":false,"mic_volume":100,"sink":"...","apps":[{"id":7,"name":"Chromium","volume":80}]}
#                                          or {"available":false} when pactl cannot reach the server
#   sound.sh set volume <0-150>           master sink volume percent
#   sound.sh set mute <on|off>
#   sound.sh set mic-volume <0-150>
#   sound.sh set app-volume <id> <0-150>  per-stream (sink-input) volume
# Every set answers with the get JSON. Values are validated as plain digits before pactl sees them.
# The tests stub pactl on PATH. In the session the server sits in the runtime dir, so fall back
# to /run/user/<uid> when XDG_RUNTIME_DIR is unset (a detached caller may not carry it).
set -euo pipefail
set +x
verb=${1:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
[[ -n ${XDG_RUNTIME_DIR:-} ]] || XDG_RUNTIME_DIR=/run/user/$(id -u)
export XDG_RUNTIME_DIR
command -v pactl >/dev/null 2>&1 || fail "pactl not found"

pct_of() { # first "<n>%" in $1
  local v
  v=$(printf '%s' "$1" | sed -n 's/.*\/[[:space:]]*\([0-9][0-9]*\)%.*/\1/p' | head -1)
  [[ $v =~ ^[0-9]+$ ]] && printf '%s' "$((10#$v))"
}

json_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/ /g' | tr -d '\r\n'
}

get() {
  local vol mute mic sink apps=''
  vol=$(pct_of "$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null)") || true
  [[ -n $vol ]] || { printf '{"available":false}\n'; return; }
  mute=$(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | grep -q 'Mute: yes' && echo true || echo false)
  sink=$(pactl get-default-sink 2>/dev/null || true)
  mic=$(pct_of "$(pactl get-source-volume @DEFAULT_SOURCE@ 2>/dev/null)") || true
  # Per-stream volumes: walk the sink-input blocks, keep id + application.name + first volume.
  local list line id='' name='' appvol='' apps_json=''
  list=$(pactl list sink-inputs 2>/dev/null || true)
  while IFS= read -r line; do
    case $line in
      'Sink Input #'*)
        if [[ -n $id && -n $name ]]; then
          apps_json+="${apps_json:+,}{\"id\":$id,\"name\":\"$(json_escape "$name")\",\"volume\":${appvol:-0}}"
        fi
        id=${line#'Sink Input #'}; id=${id%% *}; name=''; appvol=''
        [[ $id =~ ^[0-9]+$ ]] || id=''
        ;;
      *'application.name'*'"'*)
        name=${line#*\"}; name=${name%%\"*}
        ;;
      '	Volume:'*|*'Volume: front-'*)
        if [[ -z $appvol ]]; then appvol=$(pct_of "$line") || appvol=''; fi
        ;;
    esac
  done <<< "$list"
  if [[ -n $id && -n $name ]]; then
    apps_json+="${apps_json:+,}{\"id\":$id,\"name\":\"$(json_escape "$name")\",\"volume\":${appvol:-0}}"
  fi
  apps=$apps_json
  printf '{"available":true,"volume":%s,"muted":%s' "$vol" "$mute"
  [[ -n $mic ]] && printf ',"mic_volume":%s' "$mic"
  printf ',"sink":"%s","apps":[%s]}\n' "$(json_escape "$sink")" "$apps"
}

valid_pct() { [[ ${1:-} =~ ^[0-9]+$ ]] && (( 10#$1 <= 150 )); }

setv() {
  case ${1:-} in
    volume) valid_pct "${2:-}" || fail "bad volume"; pactl set-sink-volume @DEFAULT_SINK@ "${2}%" >/dev/null ;;
    mute)
      case ${2:-} in on) pactl set-sink-mute @DEFAULT_SINK@ 1 >/dev/null ;; off) pactl set-sink-mute @DEFAULT_SINK@ 0 >/dev/null ;; *) fail "usage: set mute on|off" ;; esac ;;
    mic-volume) valid_pct "${2:-}" || fail "bad mic-volume"; pactl set-source-volume @DEFAULT_SOURCE@ "${2}%" >/dev/null ;;
    app-volume)
      [[ ${2:-} =~ ^[0-9]+$ ]] || fail "bad stream id"
      valid_pct "${3:-}" || fail "bad app-volume"
      pactl set-sink-input-volume "$2" "${3}%" >/dev/null ;;
    *) fail "usage: set volume|mute|mic-volume|app-volume ..." ;;
  esac
  get
}

case $verb in
  get) get ;;
  set) shift; setv "$@" ;;
  *) fail "usage: get | set ..." ;;
esac
