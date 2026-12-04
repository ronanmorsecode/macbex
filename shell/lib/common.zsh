# Shared helpers for macbex shell scripts.

typeset -g _MACBEX_DEFAULT_PROFILE='exaltiq'

typeset -gA _MACBEX_PATH_PROFILES
_MACBEX_PATH_PROFILES=(
  '/Projects/ZTG' 'ztg'
  '/Projects/Sakok' 'sakok'
)

macbex_resolve_path() {
  local input="${1:-$PWD}"
  [[ -z "$input" ]] && input="$PWD"
  if [[ "$input" == "-" ]]; then
    print -r -- "$input"
    return 0
  fi
  if [[ "$input" != /* ]]; then
    input="$PWD/$input"
  fi
  print -r -- "${input:A}"
}

macbex_path_matches() {
  local resolved="$1"
  local pattern="$2"
  [[ -z "$pattern" ]] && return 1
  [[ "$resolved" == *"$pattern"* ]]
}

macbex_profile_for_path() {
  local resolved="$1"
  local pattern profile

  for pattern profile in ${(kv)_MACBEX_PATH_PROFILES}; do
    if macbex_path_matches "$resolved" "$pattern"; then
      print -r -- "$profile"
      return 0
    fi
  done

  print -r -- "$_MACBEX_DEFAULT_PROFILE"
}

macbex_profile_is_known() {
  local name="$1"
  local known

  [[ "$name" == "$_MACBEX_DEFAULT_PROFILE" ]] && return 0
  for known in ${(v)_MACBEX_PATH_PROFILES}; do
    [[ "$name" == "$known" ]] && return 0
  done
  return 1
}

# Normalize IDE argv into $_MACBEX_IDE_PROFILE and $_MACBEX_IDE_ARGS.
# `--use <profile>` wins over the path match. `,`, `,.`, and `.,` still mean `.`.
# Returns 1 when `--use` is present but invalid.
macbex_prepare_ide_invocation() {
  typeset -g _MACBEX_IDE_PROFILE=""
  typeset -ga _MACBEX_IDE_ARGS
  _MACBEX_IDE_ARGS=()

  local -a normalized
  local arg
  for arg in "$@"; do
    case "$arg" in
      ,|',.'|'.,')
        normalized+=('.')
        ;;
      *)
        normalized+=("$arg")
        ;;
    esac
  done

  local override=""
  local -a remaining
  local -i seen=0

  while (( ${#normalized} )); do
    arg="${normalized[1]}"
    shift normalized
    case "$arg" in
      --)
        remaining+=("$arg")
        remaining+=("${normalized[@]}")
        break
        ;;
      --use)
        if (( seen )); then
          print -u2 -- "macbex: --use given more than once"
          return 1
        fi
        if (( ${#normalized} == 0 )) || [[ "${normalized[1]}" == -* ]]; then
          print -u2 -- "macbex: --use needs a profile name"
          return 1
        fi
        override="${normalized[1]}"
        shift normalized
        seen=1
        ;;
      --use=*)
        if (( seen )); then
          print -u2 -- "macbex: --use given more than once"
          return 1
        fi
        override="${arg#--use=}"
        if [[ -z "$override" || "$override" == -* ]]; then
          print -u2 -- "macbex: --use needs a profile name"
          return 1
        fi
        seen=1
        ;;
      *)
        remaining+=("$arg")
        ;;
    esac
  done

  if [[ -n "$override" ]] && ! macbex_profile_is_known "$override"; then
    local -a known
    known=("$_MACBEX_DEFAULT_PROFILE" ${(v)_MACBEX_PATH_PROFILES})
    known=("${(o)known[@]}")
    print -u2 -- "macbex: unknown profile '${override}'"
    print -u2 -- "macbex: profiles: ${known[*]}"
    return 1
  fi

  if [[ -n "$override" ]]; then
    _MACBEX_IDE_PROFILE="$override"
  else
    _MACBEX_IDE_PROFILE="$(macbex_profile_for_path "$(macbex_ide_target_path "${remaining[@]}")")"
  fi
  _MACBEX_IDE_ARGS=("${remaining[@]}")
}

macbex_ide_target_path() {
  local arg resolved

  for arg in "$@"; do
    [[ "$arg" == -* ]] && continue
    resolved="$(macbex_resolve_path "$arg")"
    print -r -- "$resolved"
    return 0
  done

  macbex_resolve_path "$PWD"
}