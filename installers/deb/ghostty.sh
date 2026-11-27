#!/usr/bin/env bash
# Exception installer for Ghostty on Ubuntu / Debian [status: verified-live]
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
# shellcheck source=../../lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=_adapter.sh
source "$ROOT/installers/deb/_adapter.sh"

plan=false
config_only=false

while (($#)); do
  case "$1" in
    --plan|--dry-run) plan=true; shift ;;
    --config-only) config_only=true; shift ;;
    --distro) (($# >= 2)) || die "--distro requires a value"; shift 2 ;;
    -h|--help)
      printf 'Usage: %s [--plan] [--config-only]\n' "$0"
      exit 0
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

_deploy_ghostty() {
  local mode=$1
  [[ ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -eq 1 ]] && return 0
  if [[ -x $ROOT/dotfiles.sh ]]; then
    "$ROOT/dotfiles.sh" "$mode" --module ghostty --distro deb --config-only
  fi
}

_ghostty_candidate() {
  command -v apt-cache >/dev/null 2>&1 || return 1
  local candidate
  candidate="$(apt-cache policy ghostty 2>/dev/null | awk '/Candidate:/ { print $2; exit }')"
  [[ -n $candidate && $candidate != '(none)' ]] || return 1
  printf '%s\n' "$candidate"
}

if $plan; then
  printf 'Software: ghostty (distro: deb, status: verified-live)\n'
  if $config_only; then
    printf 'Packages: (skipped due to --config-only)\n'
  elif pkg_is_installed ghostty 2>/dev/null || command -v ghostty >/dev/null 2>&1; then
    printf 'Packages: ghostty (already installed)\n'
  elif candidate="$(_ghostty_candidate)"; then
    printf 'Packages: ghostty (apt candidate: %s)\n' "$candidate"
  else
    printf 'Packages: ghostty (no current apt candidate; add ppa:avengemedia/danklinux on Ubuntu or install upstream release)\n'
  fi
  printf 'Configuration:\n'
  _deploy_ghostty plan
  exit 0
fi

if ! $config_only; then
  [[ ${EUID:-$(id -u)} -ne 0 ]] || die "refusing to run as root"
  if pkg_is_installed ghostty || command -v ghostty >/dev/null 2>&1; then
    printf 'ghostty is already installed.\n'
  else
    pkg_preflight
    sudo apt-get update
    if _ghostty_candidate >/dev/null; then
      sudo apt-get install -y -- ghostty
    else
      cat >&2 <<'EOF'
ERROR: No apt candidate found for 'ghostty' in currently configured repositories.
Options:
  - Ubuntu: add the danklinux PPA (see desktops/niri/deb/install.sh) or enable universe on Ubuntu 26.04+:
      sudo add-apt-repository -y ppa:avengemedia/danklinux && sudo apt-get update && sudo apt-get install -y ghostty
  - Or deploy config only after installing Ghostty upstream:
      ./installers/install-software.sh ghostty --config-only
EOF
      exit 1
    fi
  fi
fi

_deploy_ghostty apply
