#!/usr/bin/env bash
# Generic software installer dispatcher
# Usage: ./installers/install-software.sh <software> [--distro <deb|void|arch|fedora>] [--plan] [--config-only]
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
# shellcheck source=../lib/common.sh
source "$ROOT/lib/common.sh"
if [[ -f $ROOT/lib/pkg.sh ]]; then
  # shellcheck source=../lib/pkg.sh
  source "$ROOT/lib/pkg.sh"
fi
if [[ -f $ROOT/lib/deploy.sh ]]; then
  # shellcheck source=../lib/deploy.sh
  source "$ROOT/lib/deploy.sh"
fi

usage() {
  cat <<'EOF'
Usage: install-software.sh <software> [--distro <deb|void|arch|fedora>] [--plan] [--config-only]

Dispatches to installers/<distro>/<software>.sh if present; otherwise installs
native packages from installers/<distro>/packages/<software>.txt via lib/pkg.sh,
runs installers/shared/<software>.sh if present, and deploys configuration for
<software> via lib/deploy.sh / dotfiles.sh.
EOF
}

_detect_distro_fallback() {
  if declare -F detect_distro >/dev/null 2>&1; then
    detect_distro
    return 0
  fi
  [[ -r /etc/os-release ]] || die "cannot identify operating system; pass --distro explicitly"
  local ID="" ID_LIKE=""
  # shellcheck disable=SC1091
  . /etc/os-release
  case "${ID,,}" in
    ubuntu|debian|pop|linuxmint|elementary) printf 'deb\n' ;;
    void) printf 'void\n' ;;
    arch|endeavouros|cachyos|manjaro) printf 'arch\n' ;;
    fedora) printf 'fedora\n' ;;
    *)
      case " ${ID_LIKE,,} " in
        *" debian "*|*" ubuntu "*) printf 'deb\n' ;;
        *" arch "*) printf 'arch\n' ;;
        *" fedora "*) printf 'fedora\n' ;;
        *) die "unsupported OS '${ID:-unknown}'; pass --distro <deb|void|arch|fedora>" ;;
      esac
      ;;
  esac
}

_has_manifest_module() {
  local mod=$1 manifest="$ROOT/configs/manifest.tsv"
  [[ -f $manifest ]] || return 1
  awk -F '\t' -v m="$mod" '!/^[[:space:]]*(#|$)/ && $1 == m { found=1; exit } END { exit !found }' "$manifest"
}

_deploy_module() {
  local mode=$1 mod=$2 distro=$3
  [[ ${DOTFILES_SKIP_CONFIG_DEPLOY:-0} -eq 1 ]] && return 0
  if ! _has_manifest_module "$mod"; then
    return 0
  fi
  if [[ -x $ROOT/dotfiles.sh ]]; then
    "$ROOT/dotfiles.sh" "$mode" --module "$mod" --distro "$distro" --config-only
    return $?
  fi
  if declare -F deployment_mappings >/dev/null 2>&1; then
    if [[ $mode == plan ]] && declare -F deploy_plan >/dev/null 2>&1; then
      DISTRO="$distro" deployment_mappings "$mod" | deploy_plan
      return $?
    elif [[ $mode == apply ]] && declare -F deploy_apply >/dev/null 2>&1; then
      DISTRO="$distro" deployment_mappings "$mod" | deploy_apply
      return $?
    fi
  fi
  return 0
}

software=""
distro=""
plan=false
config_only=false

while (($#)); do
  case "$1" in
    --distro)
      (($# >= 2)) || die "--distro requires a value"
      distro=$2
      shift 2
      ;;
    --plan|--dry-run)
      plan=true
      shift
      ;;
    --config-only)
      config_only=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z $software ]] || die "unexpected extra argument: $1"
      software=$1
      shift
      ;;
  esac
done

[[ -n $software ]] || { usage >&2; exit 2; }
[[ $software =~ ^[a-z][a-z0-9-]*$ ]] || die "invalid software name: $software"

if [[ -z $distro ]]; then
  distro="$(_detect_distro_fallback)"
fi
case "$distro" in
  deb|void|arch|fedora) ;;
  *) die "unsupported distro '$distro' (expected: deb, void, arch, fedora)" ;;
esac

exception_script="$ROOT/installers/$distro/$software.sh"
if [[ -x $exception_script ]]; then
  args=(--distro "$distro")
  $plan && args+=(--plan)
  $config_only && args+=(--config-only)
  exec "$exception_script" "${args[@]}"
fi

pkg_file="$ROOT/installers/$distro/packages/$software.txt"
shared_script="$ROOT/installers/shared/$software.sh"

if [[ ! -f $pkg_file && ! -x $shared_script ]] && ! _has_manifest_module "$software"; then
  die "unknown software '$software' for distro '$distro'"
fi

adapter="$ROOT/installers/$distro/_adapter.sh"
[[ -f $adapter ]] || die "missing distro adapter: $adapter"
if declare -F pkg_load_adapter >/dev/null 2>&1; then
  pkg_load_adapter "$distro"
else
  # shellcheck disable=SC1090
  source "$adapter"
fi

packages=()
if [[ -f $pkg_file ]]; then
  while IFS= read -r line; do
    line="${line%%#*}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -n $line ]] && packages+=("$line")
  done < "$pkg_file"
  if ((${#packages[@]})); then
    mapfile -t packages < <(printf '%s\n' "${packages[@]}" | sort -u)
  fi
fi

if $plan; then
  printf 'Software: %s (distro: %s, status: %s)\n' "$software" "$distro" "${PKG_STATUS:-unknown}"
  if $config_only; then
    printf 'Packages: (skipped due to --config-only)\n'
  else
    printf 'Packages: %s\n' "${packages[*]:-(none)}"
    if [[ -x $shared_script ]]; then
      printf 'Pinned runtime:\n'
      "$shared_script" plan
    fi
  fi
  if _has_manifest_module "$software"; then
    printf 'Configuration:\n'
    _deploy_module plan "$software" "$distro"
  fi
  exit 0
fi

if ! $config_only; then
  [[ ${EUID:-$(id -u)} -ne 0 ]] || die "refusing to run as root"
  if ((${#packages[@]})); then
    pkg_preflight
    missing=()
    for pkg in "${packages[@]}"; do
      pkg_is_installed "$pkg" || missing+=("$pkg")
    done
    if ((${#missing[@]})); then
      pkg_install "${missing[@]}"
    else
      printf 'All %s packages for %s are already installed.\n' "$distro" "$software"
    fi
    pkg_post_install
  fi
  if [[ -x $shared_script ]]; then
    "$shared_script" apply
  fi
fi

_deploy_module apply "$software" "$distro"
