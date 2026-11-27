#!/usr/bin/env bash
# Distro package adapter for Ubuntu / Debian (apt + dpkg)
# [status: verified-live]

PKG_DISTRO="deb"
PKG_STATUS="verified-live"

pkg_is_installed() {
  local pkg=$1
  dpkg-query -W -f='${db:Status-Abbrev}' "$pkg" 2>/dev/null | grep -q '^ii '
}

pkg_preflight() {
  command -v apt-get >/dev/null 2>&1 || die "apt-get is required"
  command -v dpkg-query >/dev/null 2>&1 || die "dpkg-query is required"
  command -v apt-cache >/dev/null 2>&1 || die "apt-cache is required"
  local pkg candidate
  local -a bad=()
  for pkg in "$@"; do
    candidate="$(apt-cache policy "$pkg" 2>/dev/null | awk '/Candidate:/ { print $2; exit }')"
    [[ -n $candidate && $candidate != '(none)' ]] || bad+=("$pkg")
  done
  ((${#bad[@]} == 0)) || die "no apt candidate for: ${bad[*]}"
}

pkg_install() {
  (($#)) || return 0
  sudo apt-get update
  pkg_preflight "$@"
  sudo apt-get install -y -- "$@"
}

_deb_compat_link() {
  local target=$1 name=$2 target_bin link
  link="$HOME/.local/bin/$name"
  command -v "$name" >/dev/null 2>&1 && return 0
  target_bin="$(command -v "$target" 2>/dev/null || true)"
  [[ -n $target_bin && -x $target_bin ]] || return 0
  [[ ! -e $link || -L $link ]] || {
    printf 'Refusing to replace unmanaged compatibility path: %s\n' "$link" >&2
    return 1
  }
  ln -sfnT -- "$target_bin" "$link"
}

pkg_post_install() {
  mkdir -p -- "$HOME/.local/bin"
  _deb_compat_link batcat bat
  _deb_compat_link fdfind fd
}
