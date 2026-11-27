#!/usr/bin/env bash
# [status: experimental] Scaffold installer for Niri on Fedora.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../../.." && pwd -P)"
PKG_FILE="$SCRIPT_DIR/packages.txt"

plan=false
config_only=false

usage() {
  cat <<'EOF'
Usage: desktops/niri/fedora/install.sh [--distro fedora] [--plan|--dry-run] [--config-only] [--non-interactive] [-h|--help]

[status: experimental] Installs Fedora Niri packages via dnf and deploys
Noctalia + Niri configurations via dotfiles.sh.
EOF
}

while (($#)); do
  case "$1" in
    --distro)
      (($# >= 2)) || { echo "--distro requires a value" >&2; exit 2; }
      shift 2
      ;;
    --distro=*) shift ;;
    --plan|--dry-run) plan=true; shift ;;
    --config-only) config_only=true; shift ;;
    --non-interactive) shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  echo "Refusing to run as root; sudo is invoked only for dnf." >&2
  exit 2
fi

mapfile -t packages < <(grep -Ev '^[[:space:]]*(#|$)' "$PKG_FILE")

if $plan; then
  echo "[fedora/niri] Status: experimental"
  if ! $config_only; then
    echo "  Packages (${#packages[@]}): ${packages[*]}"
    echo "  Note: install Noctalia from upstream release / COPR if not in default Fedora repos."
  else
    echo "  Packages: skipped (--config-only)"
  fi
  if [[ ${DOTFILES_SKIP_DEPLOY:-0} -ne 1 && ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -ne 1 ]]; then
    echo "  Config deploy: $REPO_ROOT/dotfiles.sh plan --distro fedora --module noctalia --module niri --config-only"
    if [[ -x "$REPO_ROOT/dotfiles.sh" ]]; then
      "$REPO_ROOT/dotfiles.sh" plan --distro fedora --module noctalia --module niri --config-only
    fi
  else
    echo "  Config deploy: deferred to parent dotfiles.sh transaction"
  fi
  exit 0
fi

if ! $config_only; then
  sudo dnf install -y "${packages[@]}"
  echo "Note: ensure Noctalia is installed before starting Niri."
else
  echo "Skipping dnf installation (--config-only)."
fi

if [[ ${DOTFILES_SKIP_DEPLOY:-0} -ne 1 && ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -ne 1 ]]; then
  "$REPO_ROOT/dotfiles.sh" apply --distro fedora --module noctalia --module niri --config-only
fi

if command -v niri >/dev/null 2>&1 && [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl" ]]; then
  niri validate --config "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl"
fi
