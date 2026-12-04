_macbex_force_kill() {
  local pid
  for pid in "$@"; do
    [[ -z "$pid" || "$pid" == 0 || "$pid" == 1 ]] && continue
    /bin/kill -9 "$pid" 2>/dev/null || sudo -n /bin/kill -9 "$pid" 2>/dev/null || true
  done
}

# Append the listener and the supervisors in its process group (yarn, npm, cross-env).
# The group-leader shell and this shell's own parents stay in _MACBEX_KILL_PROTECTED.
_macbex_port_kill_pids() {
  local pid="$1"
  local pgid parent parent_pgid exe
  local -A seen

  pgid="$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d '[:space:]')"
  while [[ -n "$pid" && "$pid" != 0 && "$pid" != 1 ]]; do
    [[ -n "${seen[$pid]}" || -n "${_MACBEX_KILL_PROTECTED[$pid]}" ]] && break
    seen[$pid]=1
    exe="$(ps -o comm= -p "$pid" 2>/dev/null)"
    exe="${exe##*/}"
    if [[ -n "$pgid" && "$pid" == "$pgid" ]] && [[ "$exe" == (zsh|bash|sh|fish|login|tmux|screen) ]]; then
      break
    fi
    targets+=("$pid")
    parent="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d '[:space:]')"
    [[ -z "$parent" || "$parent" == "$pid" ]] && break
    parent_pgid="$(ps -o pgid= -p "$parent" 2>/dev/null | tr -d '[:space:]')"
    [[ -n "$pgid" && "$parent_pgid" != "$pgid" ]] && break
    pid="$parent"
  done
}

killports() {
  local port pid parent
  local -a listeners targets
  local -A _MACBEX_KILL_PROTECTED
  local -i round failed=0

  parent="$$"
  while [[ -n "$parent" && "$parent" != 0 && "$parent" != 1 ]]; do
    _MACBEX_KILL_PROTECTED[$parent]=1
    parent="$(ps -o ppid= -p "$parent" 2>/dev/null | tr -d '[:space:]')"
  done
  _MACBEX_KILL_PROTECTED[0]=1
  _MACBEX_KILL_PROTECTED[1]=1

  for port in "$@"; do
    listeners=(${(f)"$(lsof -nP -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null)"})
    listeners=(${listeners:#})
    if (( $#listeners == 0 )); then
      echo "No process found on port $port"
      continue
    fi

    for (( round = 0; round < 5; round++ )); do
      listeners=(${(f)"$(lsof -nP -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null)"})
      listeners=(${listeners:#})
      (( $#listeners == 0 )) && break
      targets=()
      for pid in "${listeners[@]}"; do
        _macbex_port_kill_pids "$pid"
      done
      (( $#targets )) && _macbex_force_kill "${targets[@]}"
      sleep 0.1
    done

    listeners=(${(f)"$(lsof -nP -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null)"})
    listeners=(${listeners:#})
    if (( $#listeners == 0 )); then
      echo "Killed process on port $port"
    else
      echo "Failed to kill process on port $port (${listeners[*]})" >&2
      failed=1
    fi
  done
  return $failed
}
