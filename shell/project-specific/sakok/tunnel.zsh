# Send Sakok hosts out the normal gateway while NordVPN stays up.
# Remembers every address it routes so --clean can remove them and add nothing.

_sakok_tunnel_state_file() {
  print -r -- "${SAKOK_TUNNEL_STATE:-$HOME/.local/state/sakok-tunnel-routes}"
}

_sakok_tunnel_read_state() {
  local state ip
  state="$(_sakok_tunnel_state_file)"
  [[ -f "$state" ]] || return 0
  while IFS= read -r ip; do
    [[ $ip == <0-255>.<0-255>.<0-255>.<0-255> ]] && print -r -- "$ip"
  done < "$state"
}

_sakok_tunnel_write_state() {
  local state
  state="$(_sakok_tunnel_state_file)"
  mkdir -p "${state:h}"
  if (( $# == 0 )); then
    rm -f "$state"
    return 0
  fi
  print -rl -- "$@" > "$state"
}

# True when a host route still sends this address out a physical interface.
# A leftover host route on utun is a cloned VPN cache entry, not the bypass.
_sakok_tunnel_bypass_present() {
  local iface dest
  dest="$(route -n get "$1" 2>/dev/null | awk '/destination:/{print $2; exit}')"
  iface="$(route -n get "$1" 2>/dev/null | awk '/interface:/{print $2; exit}')"
  [[ "$dest" == "$1" ]] || return 1
  [[ "$iface" == utun* || "$iface" == ipsec* || "$iface" == ppp* ]] && return 1
  return 0
}

sakok_tunnel() {
  local -a hosts=(
    ssh.gitlab.sakok.com
    gitlab.sakok.com
    my.sakok.com
  )
  local -a extra
  local arg clean=0
  for arg in "$@"; do
    case "$arg" in
      --clean) clean=1 ;;
      -*)
        print -u2 -r -- "usage: sakok_tunnel [--clean] [host-or-ip ...]"
        return 1
        ;;
      *) extra+=("$arg") ;;
    esac
  done
  (( ${#extra} )) && hosts+=("${extra[@]}")

  local -a ips addrs remembered lines
  local -A seen_ip
  local host ip
  remembered=("${(@f)$(_sakok_tunnel_read_state)}")

  for host in "${hosts[@]}"; do
    addrs=()
    if [[ $host == <0-255>.<0-255>.<0-255>.<0-255> ]]; then
      addrs=("$host")
    else
      while IFS= read -r ip; do
        [[ -n $ip ]] && addrs+=("$ip")
      done < <(dig +time=3 +tries=1 +short "$host" A | awk '/^[0-9]+(\.[0-9]+){3}$/')
    fi
    if (( ${#addrs} == 0 )); then
      print -u2 -r -- "sakok_tunnel: no A record for ${host}"
      continue
    fi
    lines+=("  ${host} -> ${(j: :)addrs}")
    for ip in "${addrs[@]}"; do
      [[ -n ${seen_ip[$ip]} ]] && continue
      seen_ip[$ip]=1
      ips+=("$ip")
    done
  done

  if (( clean )); then
    for ip in "${remembered[@]}"; do
      [[ -z "$ip" || -n ${seen_ip[$ip]} ]] && continue
      seen_ip[$ip]=1
      ips+=("$ip")
    done
    if (( ${#ips} == 0 )); then
      print -r -- "sakok_tunnel: no routes to remove"
      return 0
    fi
    sudo bash -c '
      for ip in "$@"; do
        route -n delete -host "$ip" >/dev/null 2>&1 || true
      done
    ' bash "${ips[@]}" || return 1

    local -i failed=0
    for ip in "${ips[@]}"; do
      if _sakok_tunnel_bypass_present "$ip"; then
        print -u2 -r -- "  still routed ${ip}"
        failed=1
      else
        print -r -- "  removed ${ip}"
      fi
    done
    (( failed )) && return 1
    _sakok_tunnel_write_state
    return 0
  fi

  local gw
  gw=$(route -n get -ifscope en0 default 2>/dev/null | awk '/gateway:/{print $2; exit}')
  if [[ -z $gw ]]; then
    gw=$(netstat -rn -f inet | awk '$1=="default" && $4 !~ /^utun/ {print $2; exit}')
  fi
  if [[ -z $gw ]]; then
    print -u2 -r -- "sakok_tunnel: no gateway outside the VPN"
    return 1
  fi
  if (( ${#ips} == 0 )); then
    print -u2 -r -- "sakok_tunnel: nothing to route"
    return 1
  fi

  print -r -- "sakok_tunnel: gateway ${gw}"
  print -rl -- "${lines[@]}"
  sudo bash -c '
    gw=$1
    shift
    status=0
    for ip in "$@"; do
      route -n delete -host "$ip" >/dev/null 2>&1 || true
      route -n add -host "$ip" "$gw" || status=1
    done
    exit "$status"
  ' bash "$gw" "${ips[@]}" || return 1

  local iface
  for ip in "${ips[@]}"; do
    iface=$(route -n get "$ip" | awk '/interface:/{print $2}')
    print -r -- "  route ${ip} via ${gw} dev ${iface}"
  done

  for ip in "${remembered[@]}"; do
    [[ -z "$ip" || -n ${seen_ip[$ip]} ]] && continue
    seen_ip[$ip]=1
    ips+=("$ip")
  done
  _sakok_tunnel_write_state "${ips[@]}"
}
