#!/usr/bin/env bash
# Opt-in GNOME desktop preferences: login shell, default terminal, and KDev autostart.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd -P)"
KDEV_DESKTOP="$REPO_ROOT/configs/kitty/desktop/kdev.desktop"
AUTOSTART_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"

plan=false
yes_flag=false

usage() {
  cat <<'EOF'
Usage: desktops/gnome/preferences.sh [--plan|--dry-run] [--yes] [-h|--help]

Opt-in GNOME preference helper:
  1. Sets login shell to zsh (if installed)
  2. Sets GNOME default terminal to kitty via gsettings (if installed)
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

if $plan; then
  echo "[gnome/preferences] Planned opt-in changes:"
  if command -v zsh >/dev/null 2>&1; then
    echo "  - chsh -s $(command -v zsh)"
  else
    echo "  - chsh: skipped (zsh not found)"
  fi
  if command -v gsettings >/dev/null 2>&1 && command -v kitty >/dev/null 2>&1; then
    echo "  - gsettings set org.gnome.desktop.default-applications.terminal exec $(command -v kitty)"
    echo "  - gsettings set org.gnome.desktop.default-applications.terminal exec-arg '--'"
  else
    echo "  - gsettings terminal: skipped (gsettings or kitty not found)"
  fi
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

if command -v gsettings >/dev/null 2>&1 && command -v kitty >/dev/null 2>&1; then
  gsettings set org.gnome.desktop.default-applications.terminal exec "$(command -v kitty)"
  gsettings set org.gnome.desktop.default-applications.terminal exec-arg '--'
fi

if [[ ! -f "$KDEV_DESKTOP" ]]; then
  echo "Missing desktop entry: $KDEV_DESKTOP" >&2
  exit 1
fi

mkdir -p "$AUTOSTART_DIR"
cp "$KDEV_DESKTOP" "$AUTOSTART_DIR/kdev.desktop"
echo "Applied GNOME preferences and copied kdev.desktop to $AUTOSTART_DIR/kdev.desktop."
