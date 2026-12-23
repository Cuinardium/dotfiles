# Auxiliary Functions
for f in ~/.config/zsh/include/*; do source $f; done 

# Plugins
source ~/.config/zsh/plugins/source_plugins.zsh

# Themes
source ~/.config/zsh/themes/starship.zsh

# Aliases
for f in ~/.config/zsh/aliases/*; do source $f; done

# Environment Variables
for f in ~/.config/zsh/environment/*; do source $f; done


[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh

[ -n "$SSH_AGENT_PID" ] && trap "kill $SSH_AGENT_PID" 0
case ":$PATH:" in
    *":/home/cuini/.spicetify:"*) ;;
    *) export PATH="$PATH:/home/cuini/.spicetify" ;;
esac

# If /tmp/cwd.txt exists, cd to the directory it contains

if [ -f /tmp/cwd.txt ]; then
  cd "$(cat /tmp/cwd.txt)"
fi

# Keybindings
bindkey -e
bindkey '^p' history-search-backward
bindkey '^n' history-search-forward
bindkey '^[w' kill-region

# History
HISTSIZE=5000
HISTFILE=~/.zsh_history
SAVEHIST=$HISTSIZE
HISTDUP=erase
setopt appendhistory
setopt sharehistory
setopt hist_ignore_space
setopt hist_ignore_all_dups
setopt hist_save_no_dups
setopt hist_ignore_dups
setopt hist_find_no_dups

# Rootless Docker: talk to the per-user daemon, not /var/run/docker.sock
# (only where it exists: other machines use the system one)
_docker_sock="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/docker.sock"
[ -S "$_docker_sock" ] && export DOCKER_HOST="unix://$_docker_sock"
unset _docker_sock


# opencode
export PATH=/home/cuini/.opencode/bin:$PATH
