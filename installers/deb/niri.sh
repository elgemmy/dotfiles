#!/usr/bin/env bash
# Thin delegator for Debian/Ubuntu Niri installer [status: verified-live]
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TARGET="$ROOT/desktops/niri/deb/install.sh"
[[ -x $TARGET ]] || { printf 'ERROR: missing Niri installer: %s\n' "$TARGET" >&2; exit 2; }
exec "$TARGET" "$@"
