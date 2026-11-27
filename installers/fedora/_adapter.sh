#!/usr/bin/env bash
# Distro package adapter for Fedora Linux (dnf + rpm)
# [status: experimental]
# Harvested from elgemmy/dotfiled-fedora PR #1 (392600b4c0507c0b9c09c55745ff1f5f29fc708f)

PKG_DISTRO="fedora"
PKG_STATUS="experimental"

pkg_is_installed() {
  local pkg=$1
  [[ $pkg != curl ]] || ! rpm -q curl-minimal >/dev/null 2>&1 || return 0
  rpm -q --whatprovides "$pkg" >/dev/null 2>&1
}

pkg_preflight() {
  [[ ! -e /run/ostree-booted ]] || die "Fedora Atomic supports --config-only; package setup requires traditional Fedora"
  command -v dnf >/dev/null 2>&1 || die "dnf is required"
  command -v rpm >/dev/null 2>&1 || die "rpm is required"
}

pkg_install() {
  (($#)) || return 0
  pkg_preflight
  sudo dnf install -y -- "$@"
}

pkg_post_install() {
  return 0
}
