# Override `cursor` to pick profile + user-data-dir from the target path.
# `--use <profile>` selects that profile instead of the path match.
# The CLI may be `cursor` or `grok-build`; prefer `cursor` when both exist.

_macbex_resolve_cursor_bin() {
  local cmd bin
  if [[ -n "${_MACBEX_ORIG_cursor:-}" && -x "$_MACBEX_ORIG_cursor" ]]; then
    return 0
  fi
  typeset -g _MACBEX_ORIG_cursor=""
  for cmd in cursor grok-build; do
    bin="$(whence -p "$cmd" 2>/dev/null)" || true
    if [[ -n "$bin" && -x "$bin" ]]; then
      _MACBEX_ORIG_cursor="$bin"
      return 0
    fi
  done
  for bin in \
    /Applications/Cursor.app/Contents/Resources/app/bin/cursor \
    /Applications/Cursor.app/Contents/Resources/app/bin/grok-build
  do
    if [[ -x "$bin" ]]; then
      _MACBEX_ORIG_cursor="$bin"
      return 0
    fi
  done
  return 1
}

_macbex_cursor_user_data_dir() {
  print -r -- "${MACBEX_ROOT}/data/cursor/user-data/$1"
}

_macbex_cursor_extensions_dir() {
  print -r -- "${MACBEX_ROOT}/data/cursor/user-data/extensions/$1"
}

cursor() {
  local profile user_data_dir extensions_dir
  local -a args

  macbex_prepare_ide_invocation "$@" || return
  _macbex_resolve_cursor_bin || return
  profile="$_MACBEX_IDE_PROFILE"
  args=("${_MACBEX_IDE_ARGS[@]}")

  user_data_dir="$(_macbex_cursor_user_data_dir "$profile")"
  extensions_dir="$(_macbex_cursor_extensions_dir "$profile")"

  mkdir -p "$user_data_dir" "$extensions_dir"

  command "$_MACBEX_ORIG_cursor" \
    --locale en-US \
    --classic \
    --suppress-popups-on-startup \
    --user-data-dir "$user_data_dir" \
    --extensions-dir "$extensions_dir" \
    --profile "$profile" \
    "${args[@]}"
}

grok-build() {
  cursor "$@"
}
