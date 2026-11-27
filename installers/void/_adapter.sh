#!/usr/bin/env bash
# Distro package adapter for Void Linux (XBPS)
# [status: experimental]
# Harvested from elgemmy/void-linux-niri-backup PR #2 (298136023d0ef8708f19fa9d2124f0f590c9c57c)

PKG_DISTRO="void"
PKG_STATUS="experimental"

pkg_is_installed() {
  local pkg=$1
  xbps-query -p state "$pkg" 2>/dev/null | grep -qx installed
}

pkg_preflight() {
  command -v xbps-query >/dev/null 2>&1 || die "xbps-query is required"
  command -v xbps-install >/dev/null 2>&1 || die "xbps-install is required"
}

pkg_install() {
  (($#)) || return 0
  pkg_preflight
  sudo xbps-install -Sy -- "$@"
}

pkg_post_install() {
  return 0
}
