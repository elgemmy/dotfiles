#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$ROOT/lib/common.sh"
source "$ROOT/lib/download.sh"
case "${1:-}" in
  plan) echo '  kitty: official upstream binary installer (latest on first install; existing install preserved)' ;;
  apply|update)
    if [[ ${1:-} == update || ! -x $HOME/.local/kitty.app/bin/kitty ]]; then
      tmp=$(mktemp -d); trap 'rm -rf -- "$tmp"' EXIT
      curl --fail --location --silent --show-error https://sw.kovidgoyal.net/kitty/installer.sh --output "$tmp/kitty-installer.sh"
      sh "$tmp/kitty-installer.sh" launch=n
    fi
    [[ -x $HOME/.local/kitty.app/bin/kitty ]] || die 'upstream Kitty installation failed'
    managed_link "$HOME/.local/kitty.app/bin/kitty" "$HOME/.local/bin/kitty"
    managed_link "$HOME/.local/kitty.app/bin/kitten" "$HOME/.local/bin/kitten"
    ;;
  check)
    [[ -x $HOME/.local/kitty.app/bin/kitty && -x $HOME/.local/bin/kitty ]]
    ;;
  *) echo "Usage: $0 plan|apply|update|check" >&2; exit 2 ;;
esac
