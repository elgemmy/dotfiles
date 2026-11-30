#!/usr/bin/env bash
# Opt-in GNOME desktop preferences: login shell, default terminal, and KDev autostart.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
KDEV_DESKTOP="$REPO_ROOT/configs/kitty/desktop/kdev.desktop"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}"
AUTOSTART_DIR="$CONFIG_DIR/autostart"
TERMINAL_LIST="$CONFIG_DIR/gnome-xdg-terminals.list"
TERMINAL_ID=kitty.desktop

plan=false
yes_flag=false

usage() {
  cat <<'EOF'
Usage: desktops/gnome/preferences.sh [--plan|--dry-run] [--yes] [-h|--help]

Opt-in GNOME preference helper:
  1. Sets login shell to zsh (if installed)
  2. Sets GNOME default terminal to Kitty (if installed)
  3. Copies configs/kitty/desktop/kdev.desktop to ~/.config/autostart/kdev.desktop
EOF
}

while (($#)); do
  case "$1" in
    --plan|--dry-run) plan=true; shift ;;
    --yes|-y) yes_flag=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ ${EUID:-$(id -u)} -ne 0 ]] || { echo 'Refusing root.' >&2; exit 2; }

terminal_preference() {
  local kitty_bin data_dir temp_list
  local -a data_dirs
  if ! kitty_bin=$(command -v kitty); then
    echo '  - GNOME default terminal: skipped (Kitty not found)'
    return
  fi

  if command -v xdg-terminal-exec >/dev/null 2>&1; then
    IFS=: read -r -a data_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    for data_dir in "${XDG_DATA_HOME:-$HOME/.local/share}" "${data_dirs[@]}"; do
      [[ -n "$data_dir" && -f "$data_dir/applications/$TERMINAL_ID" ]] && break
    done
    if [[ -z "$data_dir" || ! -f "$data_dir/applications/$TERMINAL_ID" ]]; then
      echo "  - GNOME default terminal: skipped ($TERMINAL_ID not found)"
      return
    fi
    if $plan; then
      echo "  - prefer $TERMINAL_ID in $TERMINAL_LIST"
      return
    fi

    mkdir -p "$CONFIG_DIR"
    temp_list=$(mktemp "$TERMINAL_LIST.XXXXXX")
    if ! {
      printf '%s\n' "$TERMINAL_ID"
      if [[ -f "$TERMINAL_LIST" ]]; then
        awk '$0 !~ /^[[:space:]]*[+-]?kitty\.desktop[[:space:]]*$/' "$TERMINAL_LIST"
      fi
    } > "$temp_list" || ! mv -T -- "$temp_list" "$TERMINAL_LIST"; then
      rm -f -- "$temp_list"
      echo "Could not update $TERMINAL_LIST" >&2
      return 1
    fi
    echo "  - preferred $TERMINAL_ID in $TERMINAL_LIST"
  elif command -v gsettings >/dev/null 2>&1; then
    if $plan; then
      echo "  - gsettings set org.gnome.desktop.default-applications.terminal exec $kitty_bin"
      echo "  - gsettings set org.gnome.desktop.default-applications.terminal exec-arg '--'"
      return
    fi
    gsettings set org.gnome.desktop.default-applications.terminal exec "$kitty_bin"
    gsettings set org.gnome.desktop.default-applications.terminal exec-arg '--'
  else
    echo '  - GNOME default terminal: skipped (no terminal selector found)'
  fi
}

if $plan; then
  echo "[gnome/preferences] Planned opt-in changes:"
  if command -v zsh >/dev/null 2>&1; then
    echo "  - chsh -s $(command -v zsh)"
  else
    echo "  - chsh: skipped (zsh not found)"
  fi
  terminal_preference
  echo "  - copy $KDEV_DESKTOP -> $AUTOSTART_DIR/kdev.desktop"
  exit 0
fi

echo 'This opt-in script changes the login shell, default terminal, and KDev autostart.'
if ! $yes_flag; then
  read -r -p 'Continue? [y/N] ' answer
  [[ $answer =~ ^[Yy]$ ]] || exit 0
fi

if command -v zsh >/dev/null 2>&1; then
  chsh -s "$(command -v zsh)"
fi

terminal_preference

if [[ ! -f "$KDEV_DESKTOP" ]]; then
  echo "Missing desktop entry: $KDEV_DESKTOP" >&2
  exit 1
fi

mkdir -p "$AUTOSTART_DIR"
cp "$KDEV_DESKTOP" "$AUTOSTART_DIR/kdev.desktop"
echo "Applied GNOME preferences and copied kdev.desktop to $AUTOSTART_DIR/kdev.desktop."
