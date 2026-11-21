[ -f "$HOME/.local/share/zap/zap.zsh" ] && source "$HOME/.local/share/zap/zap.zsh"

# Use the generated color scheme
_imi_seq=~/.local/state/quickshell/user/generated/terminal/sequences.txt
if [ -n "$TMUX" ]; then
    _imi_seq=~/.local/state/quickshell/user/generated/terminal/sequences-pane.txt
fi
if [ -f "$_imi_seq" ]; then
    cat "$_imi_seq"
fi
unset _imi_seq

# The following lines were added by compinstall
zstyle :compinstall filename "$ZDOTDIR/.zshrc"

autoload -Uz compinit
compinit
# End of lines added by compinstall

# Source
plug "$ZDOTDIR/aliases.zsh"

plug "zsh-users/zsh-autosuggestions"
plug "zsh-users/zsh-syntax-highlighting"
plug "zap-zsh/supercharge"
plug "zap-zsh/exa"
plug "zap-zsh/vim"
plug "zap-zsh/fzf"
plug "chivalryq/git-alias"

HISTFILE="$HOME/.zsh_history"
setopt complete_in_word
bindkey -e

#eval "$(thefuck --alias)"
eval "$(starship init zsh)"
__fastfetch_once() { fastfetch; add-zsh-hook -d precmd __fastfetch_once; }
add-zsh-hook precmd __fastfetch_once
