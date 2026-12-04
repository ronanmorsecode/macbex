# Capture real binaries before overrides replace shell commands.

macbex_save_original() {
  local cmd="$1"
  local var="_MACBEX_ORIG_${cmd//-/_}"
  local bin

  bin="$(whence -p "$cmd" 2>/dev/null)" || return 1
  typeset -g "$var=$bin"
}
