#!/usr/bin/env bash
set -Eeuo pipefail

# Distro package adapter loader and deduplicated transaction helper.
# Expected functions in installers/<distro>/_adapter.sh:
#   pkg_is_installed <pkg>
#   pkg_preflight <pkg...>
#   pkg_install <pkg...>
#   pkg_post_install

PKG_LOADED_DISTRO=''

pkg_load_adapter() {
  local distro=$1
  validate_distro "$distro"
  local adapter="$REPO_ROOT/installers/$distro/_adapter.sh"
  [[ -r $adapter ]] || die "missing distro package adapter: $adapter"
  # shellcheck disable=SC1090
  source "$adapter"
  local fn
  for fn in pkg_is_installed pkg_preflight pkg_install pkg_post_install; do
    declare -F "$fn" >/dev/null 2>&1 || die "adapter $adapter missing required function: $fn"
  done
  PKG_LOADED_DISTRO="$distro"
}

pkg_file_for_module() {
  local distro=$1 module=$2
  local candidate
  for candidate in \
    "$REPO_ROOT/installers/$distro/packages/$module.txt" \
    "$REPO_ROOT/desktops/$module/$distro/packages.txt"; do
    if [[ -r $candidate ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

pkg_collect_modules() {
  local distro=$1
  shift
  validate_distro "$distro"

  local -A seen=()
  local module pkg_file line pkg
  for module in "$@"; do
    pkg_file="$(pkg_file_for_module "$distro" "$module" 2>/dev/null || true)"
    [[ -n $pkg_file ]] || continue
    while IFS= read -r line || [[ -n $line ]]; do
      line="${line%%#*}"
      for pkg in $line; do
        if [[ -z ${seen[$pkg]:-} ]]; then
          seen[$pkg]=1
          printf '%s\n' "$pkg"
        fi
      done
    done < "$pkg_file"
  done
}

pkg_filter_missing() {
  [[ -n $PKG_LOADED_DISTRO ]] || die "pkg_load_adapter must be called before pkg_filter_missing"
  local pkg
  for pkg in "$@"; do
    if ! pkg_is_installed "$pkg"; then
      printf '%s\n' "$pkg"
    fi
  done
}

pkg_install_transaction() {
  local distro=$1
  shift
  require_non_root
  pkg_load_adapter "$distro"

  local -a packages=() missing=()
  mapfile -t packages < <(pkg_collect_modules "$distro" "$@")

  if ((${#packages[@]} == 0)); then
    log_info "No native packages declared for modules ($distro): $*"
    pkg_post_install
    return 0
  fi

  mapfile -t missing < <(pkg_filter_missing "${packages[@]}")
  if ((${#missing[@]} == 0)); then
    log_info "All ${#packages[@]} native packages already installed ($distro); skipping package manager."
    pkg_post_install
    return 0
  fi

  log_info "Installing ${#missing[@]} native packages via $distro adapter: ${missing[*]}"
  pkg_preflight "${missing[@]}"
  pkg_install "${missing[@]}"
  pkg_post_install
}
