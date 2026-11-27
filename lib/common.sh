#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

STATE_DIR="$XDG_STATE_HOME/dotfiles"
DEPLOYMENTS_DIR="$STATE_DIR/deployments"
RUNTIME_ROOT="$XDG_DATA_HOME/dotfiles"
runtime_root="$RUNTIME_ROOT"

die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }
log_info() { printf 'INFO: %s\n' "$*"; }
log_warn() { printf 'WARN: %s\n' "$*" >&2; }
log_ok() { printf 'OK: %s\n' "$*"; }
log_fail() { printf 'FAIL: %s\n' "$*" >&2; }

require_non_root() {
  [[ ${EUID:-$(id -u)} -ne 0 ]] || die "refusing to run as root"
}

validate_distro() {
  case "${1:-}" in
    deb|arch|void|fedora) return 0 ;;
    *) die "unsupported distro '${1:-}'; expected one of: deb, arch, void, fedora" ;;
  esac
}

distro_status() {
  case "${1:-}" in
    deb) printf 'verified-live\n' ;;
    void|arch|fedora) printf 'experimental\n' ;;
    *) printf 'unknown\n' ;;
  esac
}

detect_distro() {
  local os_release=${1:-/etc/os-release}
  [[ -r $os_release ]] || die "cannot identify operating system (missing $os_release)"

  local detected
  detected="$(
    ID=''
    ID_LIKE=''
    # shellcheck disable=SC1090
    . "$os_release"
    id_lc="${ID,,}"
    like_lc=" ${ID_LIKE,,} "
    case "$id_lc" in
      ubuntu|debian|pop|linuxmint|elementary|kali|raspbian) printf 'deb\n' ;;
      void) printf 'void\n' ;;
      arch|cachyos|endeavouros|manjaro|garuda|artix) printf 'arch\n' ;;
      fedora|rhel|centos|rocky|almalinux|nobara|silverblue|bazzite) printf 'fedora\n' ;;
      *)
        if [[ $like_lc == *' debian '* || $like_lc == *' ubuntu '* ]]; then
          printf 'deb\n'
        elif [[ $like_lc == *' void '* ]]; then
          printf 'void\n'
        elif [[ $like_lc == *' arch '* ]]; then
          printf 'arch\n'
        elif [[ $like_lc == *' fedora '* || $like_lc == *' rhel '* ]]; then
          printf 'fedora\n'
        else
          exit 1
        fi
        ;;
    esac
  )" || die "unsupported operating system in $os_release (supported: deb, arch, void, fedora)"

  printf '%s\n' "$detected"
}

validate_module_name() {
  [[ ${1:-} =~ ^[a-z][a-z0-9-]*$ ]] || die "invalid module name: ${1:-}"
}

validate_profile() {
  local profile=${1:-}
  [[ $profile =~ ^[a-z][a-z0-9-]*$ ]] || die "invalid profile name: $profile"
  [[ -f $REPO_ROOT/profiles/$profile ]] || die "unknown profile: $profile (expected file in $REPO_ROOT/profiles/)"
}

read_profile() {
  local profile=$1
  validate_profile "$profile"
  MODULES=()
  local -A seen=()
  local line word
  while IFS= read -r line || [[ -n $line ]]; do
    line="${line%%#*}"
    for word in $line; do
      validate_module_name "$word"
      if [[ -z ${seen[$word]:-} ]]; then
        seen[$word]=1
        MODULES+=("$word")
      fi
    done
  done < "$REPO_ROOT/profiles/$profile"
  ((${#MODULES[@]})) || die "profile is empty: $profile"
}

platform_check() {
  local distro=${1:-}
  require_non_root
  if [[ -n $distro ]]; then
    validate_distro "$distro"
  else
    detect_distro >/dev/null
  fi
}

sha256_file() {
  local path=$1
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -- "$path" | awk '{ print $1 }'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 -- "$path" | awk '{ print $1 }'
  else
    die "neither sha256sum nor shasum is available"
  fi
}

resolve_abs_path() {
  readlink -f -- "$1"
}
