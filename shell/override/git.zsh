# Override `git` with macbex subcommands and safer push defaults.

: "${_MACBEX_ORIG_git:=$(whence -p git)}"

_macbex_git_has_changes() {
  command "$_MACBEX_ORIG_git" status --porcelain | grep -q .
}

_macbex_git_push() {
  local -a args extra
  local arg has_lease has_includes

  args=("$@")
  for arg in "${args[@]}"; do
    case "$arg" in
      --force-with-lease|--force-with-lease=*)
        has_lease=1
        ;;
      --force-if-includes)
        has_includes=1
        ;;
    esac
  done

  [[ -z "$has_lease" ]] && extra+=(--force-with-lease)
  [[ -z "$has_includes" ]] && extra+=(--force-if-includes)

  command "$_MACBEX_ORIG_git" push "${extra[@]}" "${args[@]}"
}

_macbex_git_branchout() {
  local new_branch="${1:-}"
  local source_branch="${2:-main}"
  local stash_msg stash_ref stashed=0

  if [[ -z "$new_branch" ]]; then
  print -u2 -r -- "usage: git branchout <new-branch> [source-branch]"
    return 1
  fi

  stash_msg="macbex-branchout-${EPOCHSECONDS:-$(date +%s)}-${$}"

  if _macbex_git_has_changes; then
    command "$_MACBEX_ORIG_git" stash push -u -m "$stash_msg" || return $?
    stash_ref="stash@{/${stash_msg}}"
    stashed=1
  fi

  command "$_MACBEX_ORIG_git" fetch origin "$source_branch" || return $?
  command "$_MACBEX_ORIG_git" checkout "$source_branch" || return $?
  command "$_MACBEX_ORIG_git" pull origin "$source_branch" || return $?
  command "$_MACBEX_ORIG_git" checkout -b "$new_branch" || return $?

  if (( stashed )); then
    command "$_MACBEX_ORIG_git" stash pop "$stash_ref" || return $?
  fi
}

_macbex_git_discard() {
  local stash_msg

  if ! _macbex_git_has_changes; then
    return 0
  fi

  stash_msg="macbex-discard-${EPOCHSECONDS:-$(date +%s)}-${$}"

  command "$_MACBEX_ORIG_git" add -A || return $?
  command "$_MACBEX_ORIG_git" stash push -u -m "$stash_msg" || return $?
  command "$_MACBEX_ORIG_git" stash drop "stash@{/${stash_msg}}" || return $?
}

_macbex_git_revert() {
  local last_msg

  last_msg="$(command "$_MACBEX_ORIG_git" log -1 --format='%s' 2>/dev/null)"
  if [[ -z "$last_msg" ]]; then
    print -u2 -r -- "error: no commits to revert"
    return 1
  fi

  command "$_MACBEX_ORIG_git" reset --soft HEAD~1 || return $?
  print -r -- "reverted commit: $last_msg"
}

_macbex_git_unamend() {
  local before after

  if ! command "$_MACBEX_ORIG_git" rev-parse --verify ORIG_HEAD >/dev/null 2>&1; then
    print -u2 -r -- "error: ORIG_HEAD not found (nothing to unamend)"
    return 1
  fi

  before="$(command "$_MACBEX_ORIG_git" log -1 --format='%h %s' 2>/dev/null)"
  command "$_MACBEX_ORIG_git" reset --soft ORIG_HEAD || return $?
  after="$(command "$_MACBEX_ORIG_git" log -1 --format='%h %s' 2>/dev/null)"
  print -r -- "unamended: $before -> $after (changes kept staged)"
}

_macbex_git_cp() {
  local branch

  branch="$(command "$_MACBEX_ORIG_git" branch --show-current 2>/dev/null)" || return $?
  if [[ -z "$branch" ]]; then
    print -u2 -r -- "error: not on a branch"
    return 1
  fi

  print -rn -- "$branch" | pbcopy
  print -r -- "copied: $branch"
}

_macbex_git_prune_branches() {
  local dry_run=0 safe=0
  local current branch track delete_flag
  local -a gone_branches failed

  while (( $# )); do
    case "$1" in
      -n|--dry-run)
        dry_run=1
        ;;
      --safe)
        safe=1
        ;;
      -h|--help)
        print -r -- "usage: git prune-branches [-n|--dry-run] [--safe]"
        print -r -- "  fetch + prune remotes, then delete local branches whose upstream is gone"
        print -r -- "  uses -D by default; --safe uses -d (refuses unmerged branches)"
        return 0
        ;;
      *)
        print -u2 -r -- "usage: git prune-branches [-n|--dry-run] [--safe]"
        return 1
        ;;
    esac
    shift
  done

  command "$_MACBEX_ORIG_git" fetch --all --prune || return $?

  current="$(command "$_MACBEX_ORIG_git" branch --show-current 2>/dev/null)"

  while IFS=$'\t' read -r branch track; do
    [[ "$track" == *"[gone]"* ]] || continue
    [[ -n "$current" && "$branch" == "$current" ]] && continue
    gone_branches+=("$branch")
  done < <(
    command "$_MACBEX_ORIG_git" for-each-ref \
      --format='%(refname:short)%09%(upstream:track)' refs/heads
  )

  if (( ${#gone_branches} == 0 )); then
    print -r -- "no stale local branches"
    return 0
  fi

  if (( dry_run )); then
    print -r -- "would delete:"
    printf '  %s\n' "${gone_branches[@]}"
    return 0
  fi

  delete_flag="-D"
  (( safe )) && delete_flag="-d"

  for branch in "${gone_branches[@]}"; do
    if command "$_MACBEX_ORIG_git" branch "$delete_flag" "$branch"; then
      continue
    fi
    failed+=("$branch")
  done

  if (( ${#failed} )); then
    print -u2 -r -- "failed to delete:"
    printf '  %s\n' "${failed[@]}" >&2
    return 1
  fi
}

_macbex_git_print_custom_help() {
  cat <<'EOF'
macbex git commands
-------------------
  branchout <new> [source]   create branch from updated source (default: main); stashes WIP
  prune-branches [-n] [--safe] delete local branches whose remote upstream is gone (-D)
  discard                    stash then drop all local changes (including untracked)
  revert                     soft-reset the latest commit (keeps changes staged)
  unamend                    undo last amend/reset via ORIG_HEAD (keeps changes staged)
  cp                         copy current branch name to clipboard
  push                       git push with --force-with-lease --force-if-includes by default
  help [command]             show this list, then real git help (or a custom command)

EOF
}

_macbex_git_help() {
  if (( $# == 0 )); then
    _macbex_git_print_custom_help
    command "$_MACBEX_ORIG_git" help
    return $?
  fi

  case "$1" in
    branchout|prune-branches|discard|revert|unamend|cp|push|help)
      _macbex_git_print_custom_help
      ;;
    *)
      command "$_MACBEX_ORIG_git" help "$@"
      ;;
  esac
}

git() {
  if (( $# == 0 )); then
    command "$_MACBEX_ORIG_git"
    return
  fi

  case "$1" in
    branchout)
      shift
      _macbex_git_branchout "$@"
      ;;
    prune-branches)
      shift
      _macbex_git_prune_branches "$@"
      ;;
    discard)
      shift
      _macbex_git_discard "$@"
      ;;
    revert)
      shift
      _macbex_git_revert "$@"
      ;;
    unamend)
      shift
      _macbex_git_unamend "$@"
      ;;
    cp)
      shift
      _macbex_git_cp "$@"
      ;;
    push)
      shift
      _macbex_git_push "$@"
      ;;
    help|--help)
      shift
      _macbex_git_help "$@"
      ;;
    *)
      command "$_MACBEX_ORIG_git" "$@"
      ;;
  esac
}
