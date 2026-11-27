#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
echo "NOTICE: install.sh is a compatibility shim; use ./dotfiles.sh for the supported CLI." >&2

if (($# == 0)); then
  exec "$ROOT/dotfiles.sh" apply
fi

case "$1" in
  plan|apply|check|doctor|restore|status|-h|--help)
    exec "$ROOT/dotfiles.sh" "$@"
    ;;
  *)
    for arg in "$@"; do
      if [[ $arg == '--plan' ]]; then
        exec "$ROOT/dotfiles.sh" plan "$@"
      fi
    done
    exec "$ROOT/dotfiles.sh" apply "$@"
    ;;
esac
