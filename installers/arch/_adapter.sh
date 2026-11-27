#!/usr/bin/env bash
# Distro package adapter for Arch Linux (pacman)
# [status: experimental]
# Harvested from elgemmy/dotfiles-arch PR #1 (fb36e8912869b800176ec9fb077b7d30157ca032)

PKG_DISTRO="arch"
PKG_STATUS="experimental"

pkg_is_installed() {
  local pkg=$1
  pacman -Q "$pkg" >/dev/null 2>&1
}

pkg_preflight() {
  command -v pacman >/dev/null 2>&1 || die "pacman is required"
}

pkg_install() {
  (($#)) || return 0
  pkg_preflight
  # Always sync and upgrade together; never perform partial upgrades on Arch.
  sudo pacman -Syu --needed -- "$@"
}

pkg_post_install() {
  return 0
}
