#!/usr/bin/env bash
# Void Linux fonts installer (Fira Code via XBPS + JetBrains Mono upstream)
# [status: experimental]
# Harvested from elgemmy/void-linux-niri-backup PR #2 (298136023d0ef8708f19fa9d2124f0f590c9c57c)
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
# shellcheck source=../../lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=_adapter.sh
source "$ROOT/installers/void/_adapter.sh"

plan=false
config_only=false
action="apply"

while (($#)); do
  case "$1" in
    --plan) plan=true; action="plan"; shift ;;
    --config-only) config_only=true; shift ;;
    --distro) (($# >= 2)) || die "--distro requires a value"; shift 2 ;;
    plan|apply|check) action=$1; shift ;;
    -h|--help)
      printf 'Usage: %s [plan|apply|check] [--plan] [--config-only]\n' "$0"
      exit 0
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

case "$action" in
  plan)
    printf '  fonts (void): Fira Code + fontconfig (XBPS), JetBrains Mono (upstream release if missing)\n'
    exit 0
    ;;
  check)
    command -v fc-list >/dev/null 2>&1 || exit 1
    fc-list | grep -qi 'JetBrains Mono'
    exit $?
    ;;
  apply)
    if $plan; then
      printf '  fonts (void): Fira Code + fontconfig (XBPS), JetBrains Mono (upstream release if missing)\n'
      exit 0
    fi
    if $config_only; then
      printf 'fonts (void): --config-only set; skipping XBPS and upstream font downloads.\n'
      exit 0
    fi
    [[ ${EUID:-$(id -u)} -ne 0 ]] || die "refusing to run as root"
    missing=()
    for pkg in font-firacode fontconfig curl jq unzip; do
      pkg_is_installed "$pkg" || missing+=("$pkg")
    done
    if ((${#missing[@]})); then
      pkg_install "${missing[@]}"
    fi
    font_home="${XDG_DATA_HOME:-$HOME/.local/share}/fonts"
    if ! fc-list | grep -qi 'JetBrains Mono'; then
      stage="$(mktemp -d)"
      trap 'rm -rf -- "$stage"' EXIT
      curl -fLsS https://api.github.com/repos/JetBrains/JetBrainsMono/releases/latest -o "$stage/release.json"
      tag="$(jq -er '.tag_name' "$stage/release.json")"
      curl -fLsS "https://github.com/JetBrains/JetBrainsMono/releases/download/$tag/JetBrainsMono-${tag#v}.zip" -o "$stage/font.zip"
      unzip -q "$stage/font.zip" 'fonts/ttf/*' -d "$stage/font"
      mkdir -p -- "$font_home"
      cp -- "$stage/font/fonts/ttf/"*.ttf "$font_home/"
      rm -rf -- "$stage"
      trap - EXIT
    fi
    fc-cache -f
    printf 'Fira Code and JetBrains Mono are ready.\n'
    ;;
esac
