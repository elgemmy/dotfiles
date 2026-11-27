#!/usr/bin/env bash
# [status: verified-live] Install Niri + Noctalia on Ubuntu/Debian and deploy configs.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../../.." && pwd -P)"
PKG_FILE="$SCRIPT_DIR/packages.txt"

plan=false
config_only=false

usage() {
  cat <<'EOF'
Usage: desktops/niri/deb/install.sh [--distro deb] [--plan|--dry-run] [--config-only] [--non-interactive] [-h|--help]

Installs Niri + Noctalia packages (via ppa:avengemedia/danklinux and pkg.noctalia.dev)
and deploys the Noctalia and Niri configurations via dotfiles.sh.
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
  echo "Refusing to run as root; sudo is invoked only for APT operations." >&2
  exit 2
fi

mapfile -t packages < <(grep -Ev '^[[:space:]]*(#|$)' "$PKG_FILE")

if $plan; then
  echo "[deb/niri] Status: verified-live"
  if ! $config_only; then
    echo "  APT repos:"
    echo "    - ppa:avengemedia/danklinux (Niri)"
    echo "    - https://pkg.noctalia.dev/deb/ (Noctalia)"
    echo "  Packages (${#packages[@]}): ${packages[*]}"
  else
    echo "  Packages: skipped (--config-only)"
  fi
  if [[ ${DOTFILES_SKIP_DEPLOY:-0} -ne 1 && ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -ne 1 ]]; then
    echo "  Config deploy: $REPO_ROOT/dotfiles.sh plan --distro deb --module noctalia --module niri --config-only"
    if [[ -x "$REPO_ROOT/dotfiles.sh" ]]; then
      "$REPO_ROOT/dotfiles.sh" plan --distro deb --module noctalia --module niri --config-only
    fi
  else
    echo "  Config deploy: deferred to parent dotfiles.sh transaction"
  fi
  exit 0
fi

configure_repos() {
  local codename=""
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    codename="$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-${UBUNTU_CODENAME:-}}")"
  fi
  [[ -n "$codename" ]] || { echo "Unable to detect distro codename from /etc/os-release" >&2; exit 1; }

  # 1. danklinux PPA for Niri
  if ! grep -Rqs 'avengemedia/danklinux' /etc/apt/sources.list /etc/apt/sources.list.d 2>/dev/null; then
    if ! command -v add-apt-repository >/dev/null 2>&1; then
      sudo apt-get update
      sudo apt-get install -y software-properties-common
    fi
    sudo add-apt-repository -y ppa:avengemedia/danklinux
  fi

  # 2. pkg.noctalia.dev APT repository
  if ! grep -Rqs 'pkg\.noctalia\.dev/deb' /etc/apt/sources.list /etc/apt/sources.list.d 2>/dev/null; then
    local keyring="/usr/share/keyrings/nickh-archive-keyring.gpg"
    if [[ ! -f "$keyring" ]]; then
      echo "Noctalia APT keyring not found at $keyring." >&2
      echo "Install the official Noctalia APT keyring per https://pkg.noctalia.dev/deb/ before re-running, or re-run with --config-only." >&2
      exit 1
    fi
    local source_file="/etc/apt/sources.list.d/noctalia-${codename}.sources"
    sudo tee "$source_file" >/dev/null <<EOF
Enabled: True
Types: deb deb-src
URIs: https://pkg.noctalia.dev/deb/
Signed-By: $keyring
Suites: ${codename}/ ${codename}-backports/
Architectures: $(dpkg --print-architecture)
EOF
  fi
}

if ! $config_only; then
  configure_repos
  sudo apt-get update
  sudo apt-get install -y "${packages[@]}"
else
  echo "Skipping APT repo setup and package installation (--config-only)."
fi

if [[ ${DOTFILES_SKIP_DEPLOY:-0} -ne 1 && ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -ne 1 ]]; then
  "$REPO_ROOT/dotfiles.sh" apply --distro deb --module noctalia --module niri --config-only
fi

if command -v niri >/dev/null 2>&1 && [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl" ]]; then
  niri validate --config "${XDG_CONFIG_HOME:-$HOME/.config}/niri/config.kdl"
fi
