#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
desktop=false editors=false config_only=false dry_run=false
for arg in "$@"; do
  case "$arg" in
    --desktop) desktop=true ;;
    --editors) editors=true ;;
    --config-only) config_only=true ;;
    --dry-run) dry_run=true ;;
    -h|--help)
      echo 'Usage: bash install.sh [--desktop] [--editors] [--config-only] [--dry-run]'
      echo 'Default: install CLI development tools and Zsh, Vim and Git ignore configs.'
      echo '  --desktop     Also install Kitty and fonts, and copy Kitty config.'
      echo '  --editors     Also copy saved VS Code, Cursor and Zed settings.'
      echo '  --config-only Copy configs without installing packages.'
      echo '  --dry-run     Show packages and files without changing anything.'
      exit 0 ;;
    *) die "unknown option: $arg (see --help)" ;;
  esac
done
# shellcheck disable=SC1091
source /etc/os-release
[[ $ID == ubuntu || $ID == debian ]] || die 'this repo supports Ubuntu and Debian only'
$dry_run || [[ $EUID -ne 0 ]] || die 'run as your normal user; the installer uses sudo for apt'
config_home=${XDG_CONFIG_HOME:-$HOME/.config}
state_home=${XDG_STATE_HOME:-$HOME/.local/state}
[[ $HOME == /* && $config_home == /* && $state_home == /* ]] || die 'HOME and XDG paths must be absolute'
packages=(ca-certificates curl git build-essential unzip zsh zsh-autosuggestions zsh-syntax-highlighting vim tmux jq ripgrep fd-find bat fzf tig python3 python3-venv pipx nodejs npm)
$desktop && packages+=(kitty fonts-dejavu-core)
sources=(dotfiles/zsh/zshrc vim/vimrc git/gitignore_global)
targets=("$HOME/.zshrc" "$HOME/.vimrc" "$config_home/git/ignore")
if $desktop; then
  sources+=(kitty/kitty.conf kitty/current-theme.conf)
  targets+=("$config_home/kitty/kitty.conf" "$config_home/kitty/current-theme.conf")
fi
if $editors; then
  sources+=(editors/vscode/settings.json editors/vscode/keybindings.json editors/cursor/settings.json editors/cursor/keybindings.json editors/zed/settings.json)
  targets+=("$config_home/Code/User/settings.json" "$config_home/Code/User/keybindings.json" "$config_home/Cursor/User/settings.json" "$config_home/Cursor/User/keybindings.json" "$config_home/zed/settings.json")
fi
# Check every input before installing packages or changing configuration.
for source_file in "${sources[@]}"; do
  [[ -f $ROOT/$source_file ]] || die "missing config: $source_file"
done
$config_only || printf 'Packages: %s\n' "${packages[*]}"
printf 'Config files:\n'; printf '  %s\n' "${targets[@]}"
$dry_run && exit 0
if ! $config_only; then
  command -v sudo >/dev/null || die 'sudo is required for package installation'
  sudo apt-get update
  sudo apt-get install -y -- "${packages[@]}"
fi
backup='' staged=''
cleanup() { [[ -z $staged ]] || rm -f -- "$staged"; }
trap cleanup EXIT
for i in "${!sources[@]}"; do
  src="$ROOT/${sources[i]}" dst="${targets[i]}"
  # Replace old repo symlinks with independent copies, even when content matches.
  if [[ ! -L $dst && -f $dst ]] && cmp -s -- "$src" "$dst"; then continue; fi
  if [[ -e $dst || -L $dst ]]; then
    if [[ -z $backup ]]; then
      mkdir -p -- "$state_home/linux-config/backups"
      backup=$(mktemp -d "$state_home/linux-config/backups/$(date -u +%Y%m%dT%H%M%SZ).XXXXXX")
      printf 'Backup: %s\n' "$backup"
    fi
    saved="$backup/${dst#/}"
    mkdir -p -- "$(dirname -- "$saved")"
    cp -a -- "$dst" "$saved"
    # A directory at a file destination needs explicit handling, never recursive deletion.
    [[ ! -d $dst || -L $dst ]] || die "directory at $dst; backed up, move it aside and rerun"
  fi
  mkdir -p -- "$(dirname -- "$dst")"
  staged=$(mktemp "$(dirname -- "$dst")/.linux-config.XXXXXX")
  cat -- "$src" > "$staged"
  chmod 644 "$staged"
  mv -fT -- "$staged" "$dst"
  staged=''
done
printf '\nDone. Run zsh to try your shell. To make it your login shell: chsh -s "$(command -v zsh)"\n'
