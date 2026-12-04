# Override `code` to pick profile + user-data-dir from the target path.
# `--use <profile>` selects that profile instead of the path match.

: "${_MACBEX_ORIG_code:=/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code}"

_macbex_code_user_data_dir() {
  print -r -- "${MACBEX_ROOT}/data/code/user-data/$1"
}

_macbex_code_extensions_dir() {
  print -r -- "${MACBEX_ROOT}/data/code/user-data/extensions/$1"
}

code() {
  local profile user_data_dir extensions_dir
  local -a args

  macbex_prepare_ide_invocation "$@" || return
  profile="$_MACBEX_IDE_PROFILE"
  args=("${_MACBEX_IDE_ARGS[@]}")

  user_data_dir="$(_macbex_code_user_data_dir "$profile")"
  extensions_dir="$(_macbex_code_extensions_dir "$profile")"

  mkdir -p "$user_data_dir" "$extensions_dir"

  command "$_MACBEX_ORIG_code" \
    --locale en-US \
    --user-data-dir "$user_data_dir" \
    --extensions-dir "$extensions_dir" \
    --profile "$profile" \
    "${args[@]}"
}
