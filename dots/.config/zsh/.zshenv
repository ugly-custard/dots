export XDG_DATA_HOME="$HOME/.local/share"
export XDG_STATE_HOME="$HOME/.local/state"
export XDG_CACHE_HOME="$HOME/.cache"

export FZF_DEFAULT_COMMANDS="fd --hidden --strip-cwd-prefix --exclude .git"
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMANDS"
export FZF_ALT_C_COMMAND="fd --type d --hidden --strip-cwd-prefix --exclude .git"
export FZF_DEFAULT_OPTS="--height 40% --layout=default --border --preview 'bat --color=always --style=header,grid --line-range :500 {}'"
export FZF_TMUX_OPTS=" -p90%,70% "
export FZF_CTRL_T_OPTS="--preview 'bat --color=always -n --line-range :500 {}'"
export FZF_ALT_C_OPTS="--preview 'eza --tree --color=always {} | head -200'"

export PI_CONFIG_DIR=".config/omp"
export PI_CODING_AGENT_DIR="$HOME/.config/omp/agent"

# Machine-specific env & secrets — not tracked in git.
[ -f "$ZDOTDIR/.zshenv.local" ] && source "$ZDOTDIR/.zshenv.local"

export PATH="$HOME/.local/bin/:$HOME/.npm-global/bin:$HOME/.bun/bin:$PATH"
