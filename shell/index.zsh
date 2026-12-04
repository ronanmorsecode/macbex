# macbex shell — source from ~/.zshrc:
#   source "$HOME/Projects/Exaltiq/macbex/shell/index.zsh"

emulate -L zsh
setopt local_options no_aliases

MACBEX_ROOT="${0:A:h:h}"
MACBEX_SHELL_DIR="${0:A:h}"
export MACBEX_ROOT

source "${MACBEX_SHELL_DIR}/lib/common.zsh"
source "${MACBEX_SHELL_DIR}/lib/originals.zsh"

# Save originals for commands we override (before loading overrides).
macbex_save_original cursor
macbex_save_original code
macbex_save_original git

# Addons: short aliases / command expansions.
for addon in "${MACBEX_SHELL_DIR}"/addon/*.zsh(N); do
  source "$addon"
done

# Overrides: replace default commands with custom behaviour.
for override in "${MACBEX_SHELL_DIR}"/override/*.zsh(N); do
  source "$override"
done

# Project-specific commands, sourced for every shell.
for script in \
  "${MACBEX_SHELL_DIR}"/project-specific/*/*.zsh(N) \
  "${MACBEX_SHELL_DIR}"/project-specific/*/*.sh(N)
do
  source "$script"
done

unset MACBEX_SHELL_DIR

# macOS interactive zsh defaults to noaliases; addons define aliases.
setopt aliases
