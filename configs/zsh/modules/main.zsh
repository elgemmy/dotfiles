# ===================================================================
# Portable Zsh Configuration for Development
# ===================================================================

# Path configuration (deduplicated)
typeset -U path PATH
export PATH="$HOME/bin:$HOME/.local/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"

# Oh My Zsh resolution (supports new dotfiles runtime, legacy runtime, and ~/.oh-my-zsh)
_dotfiles_data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
if [[ -r "$_dotfiles_data_home/dotfiles/oh-my-zsh/current/oh-my-zsh.sh" ]]; then
  export ZSH="$_dotfiles_data_home/dotfiles/oh-my-zsh/current"
elif [[ -r "$_dotfiles_data_home/linux-config/oh-my-zsh/current/oh-my-zsh.sh" ]]; then
  export ZSH="$_dotfiles_data_home/linux-config/oh-my-zsh/current"
elif [[ -r "$HOME/.oh-my-zsh/oh-my-zsh.sh" ]]; then
  export ZSH="$HOME/.oh-my-zsh"
fi
unset _dotfiles_data_home

# Using Starship prompt instead of Oh My Zsh themes
ZSH_THEME=""

# Plugins
plugins=(
  git
  zsh-syntax-highlighting
  zsh-autosuggestions
  docker
  docker-compose
  node
  python
  golang
  extract
  colored-man-pages
  command-not-found
  # Enhanced productivity plugins
  jsontools          # JSON utilities: pp_json, is_json, urlencode_json, urldecode_json
  web-search         # Search from terminal: google "query", stackoverflow "query"
  copyfile           # Copy file content to clipboard: copyfile ~/.zshrc
  sudo               # Press ESC twice to add sudo to current/previous command
)

if [[ -n "${ZSH:-}" && -r "$ZSH/oh-my-zsh.sh" ]]; then
  source "$ZSH/oh-my-zsh.sh"
fi

ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#585b70"

# ===================================================================
# Editor Configuration (Vim Integration)
# ===================================================================
export EDITOR='vim'
export VISUAL='vim'

# Enable vi mode in shell
set -o vi

# Better vi mode indicators
function zle-keymap-select {
  if [[ ${KEYMAP} == vicmd ]] ||
     [[ $1 = 'block' ]]; then
    echo -ne '\e[1 q'
  elif [[ ${KEYMAP} == main ]] ||
       [[ ${KEYMAP} == viins ]] ||
       [[ ${KEYMAP} = '' ]] ||
       [[ $1 = 'beam' ]]; then
    echo -ne '\e[5 q'
  fi
}
zle -N zle-keymap-select

# ===================================================================
# Development Environment Setup
# ===================================================================

# Use the distribution's selected JDK without assuming a version or architecture.
if command -v java >/dev/null 2>&1; then
  export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")"
fi

# Go configuration
export GOPATH="$HOME/go"
export PATH="$PATH:/usr/local/go/bin:$GOPATH/bin"

# ===================================================================
# Aliases - Development Focused
# ===================================================================

# Vim and shell aliases
alias v='vim'
alias vi='vim'
alias vimrc='vim ~/.vimrc'
alias zrc='vim ~/.zshrc'
alias zrcl='vim ~/.zshrc.local'
alias zrcw='vim ~/.zshrc.work'

# Enhanced ls aliases
alias ll='ls -la'
alias la='ls -A'
alias l='ls -CF'
alias lt='ls -ltr'
alias lh='ls -lah'

# Enhanced git aliases
alias gs='git status'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline -10'
alias gd='git diff'
alias gb='git branch'
alias gco='git checkout'

# Enhanced Git Commands
alias gst='git status -sb'           # Short format with branch info
alias glog='git log --oneline --graph --decorate --all -20'
alias gdiff='git diff --word-diff'   # Word-level diff
alias gundo='git reset --soft HEAD~1'
alias gclean='git clean -fd && git reset --hard'
alias gpull='git pull --autostash'

# Development aliases
alias py='python3'
alias pip='pip3'
alias serve='python3 -m http.server'
alias jsonpp='python3 -m json.tool'

# System aliases
alias grep='grep --color=auto'
alias fgrep='fgrep --color=auto'
alias egrep='egrep --color=auto'
alias h='history'
alias c='clear'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

# File operations
alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -i'
alias mkdir='mkdir -pv'

# Network and system info
alias myip='curl -s http://whatismyip.akamai.com/'
unalias ports 2>/dev/null || true
ports() {
    if command -v netstat >/dev/null 2>&1; then
        netstat -tulanp "$@"
    else
        ss -tulanp "$@"
    fi
}
alias meminfo='free -m -l -t'
alias cpuinfo='lscpu'
alias diskusage='df -h'

# Quick directory navigation
alias proj='cd ~/Projects'
alias docs='cd ~/Documents'
alias dwn='cd ~/Downloads'
alias repos='cd ~/Projects/repos'

# Kitty
if command -v kitty >/dev/null 2>&1; then
  alias icat='kitty +kitten icat'
  alias kdev='kitty --class kdev --detach --session "${XDG_CONFIG_HOME:-$HOME/.config}/kitty/sessions/dev.kitty-session"'
fi

# Bitwarden CLI convenience helper
bw-unlock() {
    local session
    echo "Unlocking Bitwarden..."
    if session=$(bw unlock --raw) && [[ -n "$session" ]]; then
        export BW_SESSION="$session"
        echo "Bitwarden unlocked for this terminal session."
    else
        echo "Failed to unlock Bitwarden." >&2
        return 1
    fi
}

# Prefer normal gh auth. Git credentials are not configured through Bitwarden.

# Modern CLI Tools
if command -v eza >/dev/null 2>&1; then
    alias ls='eza --icons'
    alias ll='eza -l --icons --git'
    alias la='eza -la --icons --git'
    alias lt='eza -l --sort=modified --icons'
    alias tree='eza --tree --icons'
fi

if command -v bat >/dev/null 2>&1; then
    alias cat='bat --paging=never'
    alias less='bat'
    export MANPAGER="sh -c 'col -bx | bat -l man -p'"
fi

if command -v fd >/dev/null 2>&1; then
    alias find='fd'
fi

if command -v rg >/dev/null 2>&1; then
    alias grep='rg'
fi

# Git Enhanced with tig
if command -v tig >/dev/null 2>&1; then
    alias tigs='tig status'     # Interactive git status
    alias tigl='tig'            # Interactive git log
    alias tigb='tig --branches' # All branches view
fi

# ===================================================================
# Functions - Enhanced Productivity
# ===================================================================

# Quick grep in files
grepf() {
    if [ -z "$1" ]; then
        echo "Usage: grepf <pattern> [file_pattern]"
        return 1
    fi
    local pattern=$1
    local files=${2:-"*"}
    command grep -r --include="$files" -- "$pattern" .
}

# Process management
psg() {
    ps aux | grep -v grep | grep "$1"
}

# Smart cd with fuzzy finding (requires fzf)
if command -v fzf >/dev/null 2>&1; then
    fcd() {
        local dir
        dir=$(command find "${1:-.}" -type d 2>/dev/null | fzf --height 40% --border) || return
        [[ -n "$dir" ]] && cd -- "$dir"
    }

    # Quick file editing with fuzzy search and preview
    vff() {
        local file
        local preview='cat -- {}'
        if command -v bat >/dev/null 2>&1; then
            preview='bat --color=always -- {}'
        fi
        file=$(command find . -type f 2>/dev/null | fzf --height 40% --border --preview "$preview") || return
        [[ -n "$file" ]] && vim -- "$file"
    }
fi

# Better project creation with templates
mkproject() {
    local name="$1"
    local template="${2:-basic}"

    [[ -z "$name" ]] && { echo "Usage: mkproject <name> [template]"; return 1; }

    mkdir -p ~/Projects/"$name" && cd ~/Projects/"$name" || return
    git init || return

    case "$template" in
        "node")
            echo '{"name":"'"$name"'","version":"1.0.0","main":"index.js"}' > package.json || return
            echo "console.log('Hello from $name');" > index.js || return
            ;;
        "python")
            touch requirements.txt || return
            echo "# $name" > README.md || return
            echo "#!/usr/bin/env python3" > main.py || return
            ;;
        "go")
            go mod init "$name" || return
            echo "package main\n\nimport \"fmt\"\n\nfunc main() {\n\tfmt.Println(\"Hello from $name\")\n}" > main.go || return
            ;;
        *)
            echo "# $name\n\nA new project." > README.md || return
            ;;
    esac

    echo "Created $template project: $name"
}

# Git utility functions (gwip is provided by Oh My Zsh git plugin)
gsync() {
    echo "Syncing with remote..."
    git pull --rebase --autostash && git push
}

# Git branch management
gnew() {
    [[ -z "$1" ]] && { echo "Usage: gnew <branch-name>"; return 1; }
    git checkout -b "$1"
}

gswitch() {
    local branch
    branch=$(git branch | fzf --height 20% | sed 's/^[ *]*//')
    [[ -n "$branch" ]] && git checkout "$branch"
}

# Custom clipboard helper (Wayland wl-copy first, then X11 xclip)
copydir() {
    local dir="${1:-$(pwd)}"
    [[ -d "$dir" ]] || { echo "Directory not found: $dir"; return 1; }
    local abs_dir
    abs_dir=$(realpath -- "$dir") || return
    if { [[ -n "${WAYLAND_DISPLAY:-}" ]] && command -v wl-copy >/dev/null 2>&1 &&
         printf '%s' "$abs_dir" | wl-copy; } ||
       { [[ -n "${DISPLAY:-}" ]] && command -v xclip >/dev/null 2>&1 &&
         printf '%s' "$abs_dir" | xclip -selection clipboard; }; then
        printf 'Directory path copied: %s\n' "$abs_dir"
    else
        printf 'Could not copy directory path to the clipboard: %s\n' "$abs_dir" >&2
        return 1
    fi
}

# Default browser switcher
set-default-browser() {
  local desktop_file="${1:-}"

  if [[ -z "$desktop_file" ]]; then
    printf 'Usage: set-default-browser <browser.desktop> [fallback.desktop ...]\n'
    return 2
  fi

  local data_dirs="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
  local candidate data_root
  local launcher_found=false
  for candidate in "$@"; do
    for data_root in "${XDG_DATA_HOME:-$HOME/.local/share}" "${(@s.:.)data_dirs}"; do
      if [[ -r "$data_root/applications/$candidate" ]]; then
        desktop_file="$candidate"
        launcher_found=true
        break 2
      fi
    done
  done
  if [[ "$launcher_found" != true ]]; then
    printf 'Browser launcher not found: %s\n' "$*" >&2
    return 1
  fi

  xdg-settings set default-web-browser "$desktop_file" &&
    xdg-mime default "$desktop_file" x-scheme-handler/http &&
    xdg-mime default "$desktop_file" x-scheme-handler/https &&
    xdg-mime default "$desktop_file" text/html &&
    default-browser
}

default-browser() {
  local http https html
  http=$(xdg-mime query default x-scheme-handler/http) || return
  https=$(xdg-mime query default x-scheme-handler/https) || return
  html=$(xdg-mime query default text/html) || return
  printf 'HTTP:  %s\nHTTPS: %s\nHTML:  %s\n' "$http" "$https" "$html"
}

alias use-brave='set-default-browser brave-browser.desktop'
alias use-chrome='set-default-browser google-chrome.desktop'
alias use-zen='set-default-browser app.zen_browser.zen.desktop'
alias use-firefox='set-default-browser firefox.desktop firefox_firefox.desktop'
alias use-helium='set-default-browser helium.desktop'
alias use-min='set-default-browser min.desktop'

# ===================================================================
# Development Environment Utilities
# ===================================================================

serve-py() {
    local port="${1:-8000}"
    echo "Starting Python server on port $port"
    python3 -m http.server "$port"
}

devinfo() {
    local java_version python_version go_version docker_version branch
    if java_version=$(java -version 2>&1); then
        java_version=$(printf '%s\n' "$java_version" | head -1 | cut -d'"' -f2)
    else
        java_version='Not installed'
    fi
    python_version=$(python3 --version 2>/dev/null) || python_version='Not installed'
    if go_version=$(go version 2>/dev/null); then
        go_version=${go_version#go version }
        go_version=${go_version%% *}
    else
        go_version='Not installed'
    fi
    docker_version=$(docker --version 2>/dev/null) || docker_version='Not installed'
    docker_version=${docker_version#Docker version }

    echo "=== Development Environment Info ==="
    echo "OS: $(uname -s) $(uname -r)"
    echo "Shell: $SHELL"
    echo "Java: $java_version"
    echo "Python: ${python_version#Python }"
    echo "Node.js: $(node --version 2>/dev/null || echo 'Not installed')"
    echo "Go: $go_version"
    echo "Docker: ${docker_version%%,*}"
    echo "Git: $(git --version | cut -d' ' -f3)"
    echo "Current Directory: $(pwd)"
    if branch=$(git branch --show-current 2>/dev/null) && [[ -n "$branch" ]]; then
        echo "Git Branch: $branch"
    fi
}

setup-env() {
    local project_type="$1"

    case "$project_type" in
        "node"|"js"|"javascript")
            echo "Setting up Node.js environment..."
            if [[ ! -f package.json ]]; then
                npm init -y || return
            fi
            npm install --save-dev eslint prettier || return
            echo "Node.js environment setup complete"
            ;;
        "python"|"py")
            echo "Setting up Python environment..."
            python3 -m venv venv || return
            echo "Virtual environment created. Activate with: source venv/bin/activate"
            ;;
        "go")
            echo "Setting up Go environment..."
            if [[ ! -f go.mod ]]; then
                go mod init "$(basename "$(pwd)")" || return
            fi
            echo "Go module initialized"
            ;;
        *)
            echo "Usage: setup-env <node|python|go>"
            echo "  node    - Initialize package.json, install eslint & prettier"
            echo "  python  - Create virtual environment"
            echo "  go      - Initialize go module"
            return 2
            ;;
    esac
}

# ===================================================================
# History Configuration
# ===================================================================
HISTFILE=~/.zsh_history
HISTSIZE=10000
SAVEHIST=10000
setopt SHARE_HISTORY
setopt APPEND_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_ALL_DUPS
setopt HIST_IGNORE_SPACE
setopt HIST_FIND_NO_DUPS
setopt HIST_SAVE_NO_DUPS

# ===================================================================
# Performance and Behavior
# ===================================================================
setopt AUTO_LIST
setopt AUTO_MENU
setopt ALWAYS_TO_END
setopt AUTO_CD
setopt AUTO_PUSHD
setopt PUSHD_IGNORE_DUPS
setopt PUSHD_SILENT
setopt EXTENDED_GLOB
setopt NO_CASE_GLOB

# ===================================================================
# Terminal and Display
# ===================================================================
export LESS='-R'

# ===================================================================
# Completion Enhancements
# ===================================================================
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Z}'
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#) ([0-9a-z-]#)*=01;34=0=01'
zstyle ':completion:*:*:*:*:processes' command "ps -u $USER -o pid,user,comm -w -w"

# ===================================================================
# Conditional Loading (NVM with fallback order matching OMZ)
# ===================================================================
_dotfiles_data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
if [[ -s "$_dotfiles_data_home/dotfiles/nvm/current/nvm.sh" ]]; then
  export NVM_DIR="$_dotfiles_data_home/dotfiles/nvm/current"
elif [[ -s "$_dotfiles_data_home/linux-config/nvm/current/nvm.sh" ]]; then
  export NVM_DIR="$_dotfiles_data_home/linux-config/nvm/current"
elif [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  export NVM_DIR="$HOME/.nvm"
fi
unset _dotfiles_data_home

if [[ -n "${NVM_DIR:-}" ]]; then
  [[ -s "$NVM_DIR/nvm.sh" ]] && \. "$NVM_DIR/nvm.sh"
  [[ -s "$NVM_DIR/bash_completion" ]] && \. "$NVM_DIR/bash_completion"
fi

# ===================================================================
# Minimal Portable Welcome Message
# ===================================================================
[[ $- != *i* ]] && return
_show_welcome_msg=1
[[ "$TERM_PROGRAM" == "vscode" || "$TERM_PROGRAM" == "cursor" || -n "${VSCODE_PID:-}" || -n "${CURSOR_RECORD_SESSION:-}" || "${CURSOR_INVOKED_AS:-}" == "cursor-agent" ]] && _show_welcome_msg=0

if [[ -t 1 ]]; then
    BOLD="\033[1m"; RESET="\033[0m"
    WHITE="\033[37m"; CYAN="\033[36m"; MAGENTA="\033[35m"; GREEN="\033[32m"; YELLOW="\033[33m"
else
    BOLD=""; RESET=""; WHITE=""; CYAN=""; MAGENTA=""; GREEN=""; YELLOW=""
fi

hr() {
  printf "${WHITE}%s${RESET}\n" "----------------------------------------"
}

print_welcome_msg() {
  hr
  echo -e "${MAGENTA}${BOLD}Welcome, $(whoami)!${RESET}"
  echo -e "${BOLD}Date:${RESET} $(date '+%Y-%m-%d %H:%M')"
  echo -e "${BOLD}Dir:${RESET} $(pwd)"
  if command -v git >/dev/null 2>&1 && git rev-parse --git-dir >/dev/null 2>&1; then
    printf "${BOLD}Branch:${RESET} %s\n" "$(git branch --show-current 2>/dev/null)"
  fi
  hr

  _generate_coffee_quote
  hr
}

_generate_coffee_quote() {
  local quotes=(
    "Coffee first, problems later."
    "Espresso yourself before you depresso."
    "Life happens, coffee helps."
    "Behind every successful developer is a strong cup of coffee."
    "Procaffeinating: not starting anything until coffee is brewed."
    "Java keeps my code compiling and my brain awake."
    "Beans to bytes: compile, sip, repeat."
  )
  local q="${quotes[$(($RANDOM % ${#quotes[@]} + 1))]}"
  [[ "$LANG" == *"UTF-8"* ]] && q="☕ $q"
  echo "$q" | while read -r l; do
    printf "${CYAN}%s${RESET}\n" "$l"
  done
}

if (( _show_welcome_msg )) && [[ -t 1 ]]; then
  print_welcome_msg
  alias clear='command clear && print_welcome_msg'
fi
unset _show_welcome_msg

# ===================================================================
# Starship Prompt (must be at the end)
# ===================================================================
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init zsh)"
fi
