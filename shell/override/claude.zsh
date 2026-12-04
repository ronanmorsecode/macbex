# Override `claude` to launch Claude Code through Ollama.
# Model defaults to qwen3.5:9b. Pass --model <name> to use another.
# Other arguments are forwarded to `ollama launch claude`.

claude() {
  local model="qwen3.5:9b"
  local -a args

  while (( $# )); do
    case "$1" in
      --model)
        if (( $# < 2 )) || [[ -z "$2" || "$2" == -* ]]; then
          print -u2 -r -- "usage: claude [--model <name>] [ollama launch args...]"
          return 1
        fi
        model="$2"
        shift 2
        ;;
      --model=*)
        model="${1#--model=}"
        if [[ -z "$model" ]]; then
          print -u2 -r -- "usage: claude [--model <name>] [ollama launch args...]"
          return 1
        fi
        shift
        ;;
      *)
        args+=("$1")
        shift
        ;;
    esac
  done

  CLAUDE_CODE_MAX_CONTEXT_TOKENS=262144 \
    command ollama launch claude --model "$model" "${args[@]}"
}
