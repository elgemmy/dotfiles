#!/usr/bin/env bash
# Thin delegator for Fedora Linux Niri installer [status: experimental]
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TARGET="$ROOT/desktops/niri/fedora/install.sh"
[[ -x $TARGET ]] || { printf 'ERROR: missing Niri installer: %s\n' "$TARGET" >&2; exit 2; }
exec "$TARGET" "$@"
