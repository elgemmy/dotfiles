#!/usr/bin/env bash
# Hex voice dictation helper installer for Ubuntu / Debian [status: verified-live]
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

_read_dictation_packages() {
  local line
  while IFS= read -r line; do
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -n $line ]] && printf '%s\n' "$line"
  done < "$ROOT/installers/deb/packages/dictation.txt"
}

_deploy_dictation() {
  local mode=$1
  [[ ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -eq 1 ]] && return 0
  if [[ -x $ROOT/dotfiles.sh ]]; then
    "$ROOT/dotfiles.sh" "$mode" --module dictation --distro deb --config-only
  fi
}

mapfile -t packages < <(_read_dictation_packages | sort -u)

if $plan; then
  printf 'Software: hex (distro: deb, status: verified-live)\n'
  if $config_only; then
    printf 'Packages: (skipped due to --config-only)\n'
  else
    printf 'Prerequisite packages (dictation.txt): %s\n' "${packages[*]:-(none)}"
    if command -v hex >/dev/null 2>&1; then
      printf 'Hex binary: already installed (%s)\n' "$(command -v hex)"
    else
      printf 'Hex binary: install upstream .deb from https://anoma.ly/hex (see guides/hex.md)\n'
    fi
  fi
  printf 'Configuration (dictation module: hex-desktop + overlays/dictation.kdl):\n'
  _deploy_dictation plan
  printf 'Runbook: %s\n' "$ROOT/guides/hex.md"
  exit 0
fi

if ! $config_only; then
  [[ ${EUID:-$(id -u)} -ne 0 ]] || die "refusing to run as root"
  pkg_preflight
  missing=()
  for pkg in "${packages[@]}"; do
    pkg_is_installed "$pkg" || missing+=("$pkg")
  done
  if ((${#missing[@]})); then
    pkg_install "${missing[@]}"
  else
    printf 'All dictation prerequisite packages are already installed.\n'
  fi
fi

_deploy_dictation apply

if command -v hex >/dev/null 2>&1; then
  printf 'Hex detected at %s.\n' "$(command -v hex)"
else
  cat <<'EOF'
Next steps to complete Hex installation:
  1. Download and install the Hex .deb package from https://anoma.ly/hex:
       sudo apt-get install ./hex_*.deb
  2. Configure portable settings via `hex settings set` (see guides/hex.md).
EOF
fi
printf 'Full setup, hex-desktop wrapper details, and verification steps: %s\n' "$ROOT/guides/hex.md"
