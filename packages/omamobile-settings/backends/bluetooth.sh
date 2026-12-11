#!/bin/bash
# SPDX-License-Identifier: MIT
# Bluetooth for the Settings app's Bluetooth page. Prints one line of JSON.
#   bluetooth.sh get              {"available":true,"powered":true,"discovering":false,"devices":[{"token":"d0","name":"Headphones","paired":true,"connected":true}]}
#   bluetooth.sh set power on|off then prints the get answer
#   bluetooth.sh set scan on|off  scan on runs under a 12 s timeout in the backend, never open-ended
#   bluetooth.sh set pair TOKEN   pair (and trust) the device, then prints the get answer
#   bluetooth.sh set connect TOKEN / set disconnect TOKEN
# Available only where bluetoothctl exists and a default controller answers `show`; anywhere
# else {"available":false,"powered":false,"discovering":false,"devices":[]}, and set changes
# nothing. Only the first controller is considered.
#
# Tokens, not addresses or names: the runner may pass only [a-z0-9] words, so QML never sends
# a MAC or a device name. This script enumerates devices the same way for get and for every
# set (paired devices first, then the rest `devices` lists; connected first within that),
# hands out tokens d0, d1, ... and resolves a token back to the MAC itself before acting.
# If discovery changes the list between listing and tapping, a token can land on a neighbour
# — the same trade-off as the Wi-Fi page, accepted so no address crosses ActionRunner in argv.
#
# Pairing agents: this script registers no agent of its own and must not fight one.
# omamobile-bt-agent is the shell session's agent — the quick-settings Bluetooth panel runs
# it while open to answer numeric-comparison, passkey and PIN requests. A `pair` from here
# therefore finishes only for Just Works devices (or while that panel/agent is handling the
# request); a device that asks for a code is confirmed in the quick-settings panel, never
# typed into Settings. The test puts stand-in bluetoothctl/timeout first on PATH.
set -euo pipefail
set +x
verb=${1:-}; key=${2:-}; value=${3:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
max_devices=16
scan_seconds=12

json_escape() {
  local s=$1 out='' c hex i
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    case $c in
      '"') out+='\"' ;;
      '\') out+='\\' ;;
      $'\n') out+='\n' ;;
      $'\r') out+='\r' ;;
      $'\t') out+='\t' ;;
      $'\b') out+='\b' ;;
      $'\f') out+='\f' ;;
      *) if [[ $c < ' ' ]]; then printf -v hex '\\u%04x' "'$c"; out+="$hex"; else out+="$c"; fi ;;
    esac
  done
  printf '%s' "$out"
}

trim() {
  local v=$1
  v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
  printf '%s' "$v"
}

mac_re='^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$'

# Fill DEV_MAC/DEV_NAME/DEV_PAIRED/DEV_CONN (paired first, then the rest; stable within).
load_devices() {
  DEV_MAC=(); DEV_NAME=(); DEV_PAIRED=(); DEV_CONN=()
  local out line info kname kalias name paired conn seen i
  local w1 w2 restname
  out=$(LC_ALL=C bluetoothctl paired-devices 2>/dev/null) || out=''
  while IFS= read -r line; do
    read -r w1 w2 restname <<< "$line"
    [[ ${w1:-} == Device && ${w2:-} =~ $mac_re ]] || continue
    DEV_MAC+=("$w2"); DEV_NAME+=("${restname:-}"); DEV_PAIRED+=(true); DEV_CONN+=(false)
  done <<< "$out"
  out=$(LC_ALL=C bluetoothctl devices 2>/dev/null) || out=''
  while IFS= read -r line; do
    read -r w1 w2 restname <<< "$line"
    [[ ${w1:-} == Device && ${w2:-} =~ $mac_re ]] || continue
    seen=false
    for ((i = 0; i < ${#DEV_MAC[@]}; i++)); do [[ ${DEV_MAC[i]} == "$w2" ]] && seen=true; done
    [[ $seen == true ]] && continue
    DEV_MAC+=("$w2"); DEV_NAME+=("${restname:-}"); DEV_PAIRED+=(false); DEV_CONN+=(false)
  done <<< "$out"
  # Per-device truth from `info`: Alias wins over Name (it is the name the user set),
  # and an unnamed device shows its address, which is all that is known about it.
  for ((i = 0; i < ${#DEV_MAC[@]}; i++)); do
    info=$(LC_ALL=C bluetoothctl info "${DEV_MAC[i]}" 2>/dev/null) || info=''
    kname=''; kalias=''; paired=''; conn=''
    while IFS= read -r line; do
      line=$(trim "$line")
      case $line in
        Name:*) kname=$(trim "${line#Name:}") ;;
        Alias:*) kalias=$(trim "${line#Alias:}") ;;
        Paired:*) paired=$(trim "${line#Paired:}") ;;
        Connected:*) conn=$(trim "${line#Connected:}") ;;
      esac
    done <<< "$info"
    name=${DEV_NAME[i]}
    [[ -n $kalias ]] && name=$kalias
    [[ -n $kname && -z $kalias ]] && name=$kname
    [[ -n $name ]] || name=${DEV_MAC[i]}
    DEV_NAME[i]=$name
    [[ $paired == yes ]] && DEV_PAIRED[i]=true
    [[ $conn == yes ]] && DEV_CONN[i]=true
  done
  # Stable partition: connected first, then paired, keeping the order within each group.
  local m_mac=() m_name=() m_paired=() m_conn=() pass want_c want_p j
  for pass in 0 1 2 3; do
    case $pass in
      0) want_c=true; want_p=true ;;
      1) want_c=true; want_p=false ;;
      2) want_c=false; want_p=true ;;
      *) want_c=false; want_p=false ;;
    esac
    for ((j = 0; j < ${#DEV_MAC[@]}; j++)); do
      if [[ ${DEV_CONN[j]} == $want_c && ${DEV_PAIRED[j]} == $want_p ]]; then
        m_mac+=("${DEV_MAC[j]}"); m_name+=("${DEV_NAME[j]}"); m_paired+=("${DEV_PAIRED[j]}"); m_conn+=("${DEV_CONN[j]}")
      fi
    done
  done
  if (( ${#m_mac[@]} > 0 )); then
    DEV_MAC=(); DEV_NAME=(); DEV_PAIRED=(); DEV_CONN=()
    for ((j = 0; j < ${#m_mac[@]}; j++)); do
      DEV_MAC+=("${m_mac[j]}"); DEV_NAME+=("${m_name[j]}"); DEV_PAIRED+=("${m_paired[j]}"); DEV_CONN+=("${m_conn[j]}")
    done
  fi
}

powered_state() {
  local out line v=''
  out=$(LC_ALL=C bluetoothctl show 2>/dev/null) || return 1
  [[ $out == *"No default controller available"* ]] && return 1
  while IFS= read -r line; do
    line=$(trim "$line")
    case $line in
      Powered:*) v=$(trim "${line#Powered:}"); [[ $v == yes ]] && echo on || echo off; return 0 ;;
    esac
  done <<< "$out"
  return 1
}

discovering_state() {
  local out line v
  out=$(LC_ALL=C bluetoothctl show 2>/dev/null) || { echo false; return; }
  while IFS= read -r line; do
    line=$(trim "$line")
    case $line in
      Discovering:*) v=$(trim "${line#Discovering:}"); [[ $v == yes ]] && echo true || echo false; return ;;
    esac
  done <<< "$out"
  echo false
}

print_get() {
  local on=$1 i out nets='' esc
  if [[ $on == on ]]; then out='{"available":true,"powered":true'; else out='{"available":true,"powered":false'; fi
  out+=",\"discovering\":$(discovering_state),\"devices\":["
  for ((i = 0; i < ${#DEV_MAC[@]} && i < max_devices; i++)); do
    esc=$(json_escape "${DEV_NAME[i]}")
    [[ -n $nets ]] && nets+=','
    nets+="{\"token\":\"d$i\",\"name\":\"$esc\",\"paired\":${DEV_PAIRED[i]},\"connected\":${DEV_CONN[i]}}"
  done
  out+="$nets]}"
  printf '%s\n' "$out"
}

unavailable() { printf '{"available":false,"powered":false,"discovering":false,"devices":[]}\n'; }

get() {
  local on
  command -v bluetoothctl >/dev/null 2>&1 || { unavailable; return; }
  on=$(powered_state) || { unavailable; return; }
  load_devices
  print_get "$on"
}

resolve() {
  # $1 is a token; sets RESOLVED_MAC or fails (in this shell, so the JSON error is printed)
  local token=$1 idx
  [[ $token =~ ^d[0-9]{1,2}$ ]] || fail "bad token"
  load_devices
  idx=${token#d}; idx=$((10#$idx))
  (( idx < ${#DEV_MAC[@]} && idx < max_devices )) || fail "device not found"
  RESOLVED_MAC=${DEV_MAC[idx]}
}

case $verb in
get) get ;;
set)
  command -v bluetoothctl >/dev/null 2>&1 || fail "Bluetooth is unavailable on this phone"
  powered_state >/dev/null || fail "Bluetooth is unavailable on this phone"
  case $key in
    power)
      case $value in on|off) ;; *) fail "bad value" ;; esac
      LC_ALL=C bluetoothctl power "$value" >/dev/null 2>&1 || fail "could not change Bluetooth"
      get ;;
    scan)
      case $value in on|off) ;; *) fail "bad value" ;; esac
      [[ $(powered_state) == on ]] || fail "Bluetooth is off"
      if [[ $value == on ]]; then
        if command -v timeout >/dev/null 2>&1; then
          rc=0
          LC_ALL=C timeout "$scan_seconds" bluetoothctl scan on >/dev/null 2>&1 || rc=$?
          # 124: the timeout ended a scan that ran its full window — that is success here
          [[ $rc == 0 || $rc == 124 ]] || fail "could not start scanning"
        else
          LC_ALL=C bluetoothctl scan on >/dev/null 2>&1 || fail "could not start scanning"
        fi
      else
        # Idempotent: `bluetoothctl scan off` errors when discovery is
        # already stopped (verified on device); success is simply
        # "not discovering" afterwards.
        LC_ALL=C bluetoothctl scan off >/dev/null 2>&1 || true
        [[ $(discovering_state) == false ]] || fail "could not stop scanning"
      fi
      get ;;
    pair)
      resolve "$value"; mac=$RESOLVED_MAC
      [[ $(powered_state) == on ]] || fail "Bluetooth is off"
      out=$(LC_ALL=C bluetoothctl pair "$mac" 2>&1) || fail "could not pair that device"
      LC_ALL=C bluetoothctl trust "$mac" >/dev/null 2>&1 || true
      get ;;
    connect)
      resolve "$value"; mac=$RESOLVED_MAC
      [[ $(powered_state) == on ]] || fail "Bluetooth is off"
      LC_ALL=C bluetoothctl trust "$mac" >/dev/null 2>&1 || true
      LC_ALL=C bluetoothctl connect "$mac" >/dev/null 2>&1 || fail "could not connect to that device"
      get ;;
    disconnect)
      resolve "$value"; mac=$RESOLVED_MAC
      [[ $(powered_state) == on ]] || fail "Bluetooth is off"
      LC_ALL=C bluetoothctl disconnect "$mac" >/dev/null 2>&1 || fail "could not disconnect that device"
      get ;;
    *) fail "unknown key" ;;
  esac ;;
*) fail "usage: get|set power on|off|set scan on|off|set pair TOKEN|set connect TOKEN|set disconnect TOKEN" ;;
esac
