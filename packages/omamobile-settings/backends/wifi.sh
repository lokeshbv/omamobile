#!/bin/bash
# SPDX-License-Identifier: MIT
# Wi-Fi for the Settings app's Wi-Fi page. Prints one line of JSON.
#   wifi.sh get                 {"available":true,"radio_on":true,"connected":{"ssid":"Home","signal":80},"networks":[{"token":"n0","ssid":"Home","signal":80,"secure":true,"known":true,"connected":true}]}
#                               ("connected" is null when no network is up; "secure" is false for an open network;
#                                "known" says a saved connection profile of this name exists)
#   wifi.sh refresh             the get answer, after asking NetworkManager to scan again
#   wifi.sh set radio on|off    then prints the get answer
#   wifi.sh set connect nN      connect to network N of the last list (a token, see below)
#   wifi.sh set disconnect      disconnect the network that is up, then prints the get answer
# Available only where nmcli exists and NetworkManager answers the radio query; anywhere else
# {"available":false,"radio_on":false,"connected":null,"networks":[]}, and set changes nothing.
#
# Tokens, not names: the runner may pass only [a-z0-9] words, so QML never sends an SSID, and
# this script re-derives the list (deduplicated by SSID, strongest first, the connected one
# first) and resolves token nN to the SSID itself, inside the backend. A token therefore means
# "the Nth network as listed"; if the scan changes between listing and tapping, it can land on
# a neighbour. That is the price of never putting a name in argv, and it is why the list here
# is recomputed with --rescan no for connect: same cached scan the page showed.
# Passwords: a secured network with no saved profile cannot be joined from here. A PSK must
# never travel as an argument (the runner's argv is visible and its regex forbids it), and
# this script holds no plumbing to feed one to nmcli --ask on stdin, so set connect refuses
# it and says to use the quick-settings Wi-Fi panel, which can ask safely. Open networks and
# saved networks (whose profile already holds the secret, in NetworkManager's own store) do
# connect. Test puts a stand-in nmcli first on PATH; nothing real is run then.
set -euo pipefail
set +x
verb=${1:-}; key=${2:-}; value=${3:-}
fail() { printf '{"error":"%s"}\n' "$1"; exit 2; }
max_networks=16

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

# nmcli -t escapes ':' and '\' in a field with a backslash. Undo that for one field.
t_unescape() {
  local s=$1 out='' c n i
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    if [[ $c == '\' ]] && (( i + 1 < ${#s} )); then
      n=${s:i+1:1}
      if [[ $n == ':' || $n == '\' ]]; then out+="$n"; ((i++)); continue; fi
    fi
    out+="$c"
  done
  printf '%s' "$out"
}

# Split one nmcli -t line on unescaped colons into the global array SF.
split_t() {
  local s=$1 cur='' c i
  SF=()
  for ((i = 0; i < ${#s}; i++)); do
    c=${s:i:1}
    if [[ $c == '\' ]] && (( i + 1 < ${#s} )); then
      cur+="$c${s:i+1:1}"; ((i++)); continue
    fi
    if [[ $c == ':' ]]; then SF+=("$cur"); cur=''; continue; fi
    cur+="$c"
  done
  SF+=("$cur")
}

radio_state() {
  local v
  v=$(LC_ALL=C nmcli radio wifi 2>/dev/null) || return 1
  case $v in enabled) echo on ;; disabled) echo off ;; *) return 1 ;; esac
}

# The saved connection names (unescaped), one per element of SAVED.
load_saved() {
  SAVED=()
  local out line
  out=$(LC_ALL=C nmcli -t -f NAME,TYPE connection show 2>/dev/null) || return 1
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    split_t "$line"
    [[ ${SF[1]:-} == 802-11-wireless || ${SF[1]:-} == wifi ]] || continue
    SAVED+=("$(t_unescape "${SF[0]}")")
  done <<< "$out"
}

is_saved() {
  local want=$1 s i
  for ((i = 0; i < ${#SAVED[@]}; i++)); do [[ ${SAVED[i]} == "$want" ]] && return 0; done
  return 1
}

# Fill NET_SSID/NET_SIGNAL/NET_SECURE/NET_CONN/NET_KNOWN from nmcli's list: deduplicated by
# SSID (strongest kept), then ordered connected-first and by signal, strongest first.
load_networks() {
  local rescan=$1 out line i j ssid sig sec conn known best tmp
  NET_SSID=(); NET_SIGNAL=(); NET_SECURE=(); NET_CONN=(); NET_KNOWN=()
  if [[ $rescan == yes ]]; then
    out=$(LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list 2>/dev/null) || return 1
  else
    out=$(LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null) || return 1
  fi
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    split_t "$line"
    ssid=$(t_unescape "${SF[1]:-}")
    [[ -n $ssid ]] || continue
    sig=${SF[2]:-0}
    [[ $sig =~ ^[0-9]+$ ]] || sig=0
    sig=$((10#$sig))
    sec=${SF[3]:-}
    if [[ $sec == '--' || -z $sec ]]; then sec=false; else sec=true; fi
    if [[ ${SF[0]:-} == '*' ]]; then conn=true; else conn=false; fi
    best=-1
    for ((i = 0; i < ${#NET_SSID[@]}; i++)); do
      if [[ ${NET_SSID[i]} == "$ssid" ]]; then best=$i; break; fi
    done
    if (( best >= 0 )); then
      # keep the strongest sighting of this SSID (and its connection state)
      if (( sig > NET_SIGNAL[best] )); then NET_SIGNAL[best]=$sig; fi
      if [[ $conn == true ]]; then NET_CONN[best]=true; fi
      if [[ $sec == true ]]; then NET_SECURE[best]=true; fi
    else
      NET_SSID+=("$ssid"); NET_SIGNAL+=("$sig"); NET_SECURE+=("$sec"); NET_CONN+=("$conn"); NET_KNOWN+=(false)
    fi
  done <<< "$out"
  # bubble sort: connected first, then signal descending (lists are short)
  local n=${#NET_SSID[@]}
  for ((i = 0; i < n; i++)); do
    for ((j = 0; j < n - 1 - i; j++)); do
      if [[ ${NET_CONN[j]} == false && ${NET_CONN[j+1]} == true ]] ||
         [[ ${NET_CONN[j]} == ${NET_CONN[j+1]} && ${NET_SIGNAL[j]} -lt ${NET_SIGNAL[j+1]} ]]; then
        tmp=${NET_SSID[j]}; NET_SSID[j]=${NET_SSID[j+1]}; NET_SSID[j+1]=$tmp
        tmp=${NET_SIGNAL[j]}; NET_SIGNAL[j]=${NET_SIGNAL[j+1]}; NET_SIGNAL[j+1]=$tmp
        tmp=${NET_SECURE[j]}; NET_SECURE[j]=${NET_SECURE[j+1]}; NET_SECURE[j+1]=$tmp
        tmp=${NET_CONN[j]}; NET_CONN[j]=${NET_CONN[j+1]}; NET_CONN[j+1]=$tmp
      fi
    done
  done
  for ((i = 0; i < n; i++)); do
    if is_saved "${NET_SSID[i]}"; then NET_KNOWN[i]=true; fi
  done
}

print_get() {
  local on=$1 i out nets='' conn='null' esc
  out='{"available":true'
  if [[ $on == on ]]; then out+=',"radio_on":true'; else out+=',"radio_on":false'; fi
  local n=${#NET_SSID[@]}
  for ((i = 0; i < n; i++)); do
    if [[ ${NET_CONN[i]} == true ]]; then
      esc=$(json_escape "${NET_SSID[i]}")
      conn="{\"ssid\":\"$esc\",\"signal\":${NET_SIGNAL[i]}}"
      break
    fi
  done
  out+=",\"connected\":$conn,\"networks\":["
  for ((i = 0; i < n && i < max_networks; i++)); do
    esc=$(json_escape "${NET_SSID[i]}")
    [[ -n $nets ]] && nets+=','
    nets+="{\"token\":\"n$i\",\"ssid\":\"$esc\",\"signal\":${NET_SIGNAL[i]},\"secure\":${NET_SECURE[i]},\"known\":${NET_KNOWN[i]},\"connected\":${NET_CONN[i]}}"
  done
  out+="$nets]}"
  printf '%s\n' "$out"
}

unavailable() { printf '{"available":false,"radio_on":false,"connected":null,"networks":[]}\n'; }

get() {
  local rescan=${1:-no} on
  command -v nmcli >/dev/null 2>&1 || { unavailable; return; }
  on=$(radio_state) || { unavailable; return; }
  load_saved || SAVED=()
  if [[ $on == on ]]; then load_networks "$rescan" || { unavailable; return; }
  else NET_SSID=(); fi
  print_get "$on"
}

case $verb in
get) get no ;;
refresh)
  command -v nmcli >/dev/null 2>&1 || fail "Wi-Fi is unavailable on this phone"
  radio_state >/dev/null || fail "Wi-Fi is unavailable on this phone"
  get yes ;;
set)
  command -v nmcli >/dev/null 2>&1 || fail "Wi-Fi is unavailable on this phone"
  radio_state >/dev/null || fail "Wi-Fi is unavailable on this phone"
  case $key in
    radio)
      case $value in on|off) ;; *) fail "bad value" ;; esac
      LC_ALL=C nmcli radio wifi "$value" >/dev/null 2>&1 || fail "could not change Wi-Fi"
      get no ;;
    connect)
      [[ $value =~ ^n[0-9]{1,2}$ ]] || fail "bad token"
      [[ $(radio_state) == on ]] || fail "Wi-Fi is off"
      load_saved || SAVED=()
      load_networks no || fail "could not read Wi-Fi networks"
      idx=${value#n}; idx=$((10#$idx))
      (( idx < ${#NET_SSID[@]} && idx < max_networks )) || fail "network not found"
      ssid=${NET_SSID[idx]}
      if [[ ${NET_CONN[idx]} == true ]]; then get no
      elif [[ ${NET_SECURE[idx]} == true && ${NET_KNOWN[idx]} != true ]]; then
        fail "That network needs a password, which cannot be sent safely from Settings. Enter it in the quick-settings Wi-Fi panel."
      else
        LC_ALL=C nmcli device wifi connect "$ssid" >/dev/null 2>&1 || fail "could not connect to that network"
        get no
      fi ;;
    disconnect)
      [[ -z $value ]] || fail "bad value"
      load_saved || SAVED=()
      load_networks no || fail "could not read Wi-Fi networks"
      ssid=''
      for ((i = 0; i < ${#NET_SSID[@]}; i++)); do
        if [[ ${NET_CONN[i]} == true ]]; then ssid=${NET_SSID[i]}; break; fi
      done
      if [[ -z $ssid ]]; then get no
      else
        LC_ALL=C nmcli connection down "$ssid" >/dev/null 2>&1 || fail "could not disconnect"
        get no
      fi ;;
    *) fail "unknown key" ;;
  esac ;;
*) fail "usage: get|refresh|set radio on|off|set connect TOKEN|set disconnect" ;;
esac
