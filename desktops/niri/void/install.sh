#!/usr/bin/env bash
# [status: experimental] Install Niri + Noctalia on Void Linux and deploy configs.
# Harvested from elgemmy/void-linux-niri-backup (main 6624e84 + PR #2 2981360).
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../../.." && pwd -P)"
PKG_FILE="$SCRIPT_DIR/packages.txt"

plan=false
config_only=false

usage() {
  cat <<'EOF'
Usage: desktops/niri/void/install.sh [--distro void] [--plan|--dry-run] [--config-only] [--non-interactive] [-h|--help]

[status: experimental] Installs Niri + Noctalia via XBPS, enables runit services
(dbus, elogind, gdm), and deploys the Noctalia and Niri configurations via dotfiles.sh.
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
  echo "Refusing to run as root; sudo is invoked only for XBPS and runit operations." >&2
  exit 2
fi

mapfile -t packages < <(grep -Ev '^[[:space:]]*(#|$)' "$PKG_FILE")
services=(dbus elogind gdm)

if $plan; then
  echo "[void/niri] Status: experimental"
  if ! $config_only; then
    echo "  Packages (${#packages[@]}): ${packages[*]}"
    echo "  Runit services: ${services[*]} (symlinks in /var/service/)"
  else
    echo "  Packages & runit services: skipped (--config-only)"
  fi
  if [[ ${DOTFILES_SKIP_DEPLOY:-0} -ne 1 && ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -ne 1 ]]; then
    echo "  Config deploy: $REPO_ROOT/dotfiles.sh plan --distro void --module noctalia --module niri --config-only"
    if [[ -x "$REPO_ROOT/dotfiles.sh" ]]; then
      "$REPO_ROOT/dotfiles.sh" plan --distro void --module noctalia --module niri --config-only
    fi
  else
    echo "  Config deploy: deferred to parent dotfiles.sh transaction"
  fi
  echo "  Note: ensure \$HOME/.local/bin is in Niri's session PATH (e.g. ~/.profile) for PATH-based helpers like hex-desktop."
  exit 0
fi

if ! $config_only; then
  sudo xbps-install -Sy "${packages[@]}"
  for svc in "${services[@]}"; do
    if [[ -d "/etc/sv/$svc" && ! -e "/var/service/$svc" ]]; then
      sudo ln -s "/etc/sv/$svc" "/var/service/$svc"
    fi
  done
else
  echo "Skipping XBPS package install and runit services (--config-only)."
fi

if [[ ${DOTFILES_SKIP_DEPLOY:-0} -ne 1 && ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -ne 1 ]]; then
  "$REPO_ROOT/dotfiles.sh" apply --distro void --module noctalia --module niri --config-only
fi

if command -v niri >/dev/null 2>&1 && [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl" ]]; then
  niri validate --config "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl"
fi

echo "Void note: ensure \$HOME/.local/bin is exported in Niri's session PATH (e.g. ~/.profile)."
echo "If GDM is not yet running, start services with: sudo sv up dbus elogind gdm"
