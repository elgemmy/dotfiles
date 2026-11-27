#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
# shellcheck disable=SC1091
source "$ROOT/versions.conf"
# shellcheck source=../../lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=../../lib/download.sh
source "$ROOT/lib/download.sh"

_require_glibc_x86_64() {
  if declare -F require_upstream_runtime >/dev/null 2>&1; then
    require_upstream_runtime
    return 0
  fi
  [[ $(uname -m) == x86_64 || $(uname -m) == amd64 ]] && getconf GNU_LIBC_VERSION >/dev/null 2>&1 \
    || die 'upstream runtimes require x86_64 glibc; use --config-only on musl or other platforms'
}

action=${1:-}
runtime_root="${DOTFILES_RUNTIME_ROOT:-$XDG_DATA_HOME/dotfiles}"
nvm_root="$runtime_root/nvm"
nvm_version_dir="$nvm_root/$NVM_COMMIT"

load_nvm() {
  export NVM_DIR="$nvm_root/current"
  # shellcheck disable=SC1091
  source "$NVM_DIR/nvm.sh"
}

case "$action" in
  plan)
    printf '  node: Node %s through NVM %s (%s) (root: %s)\n' \
      "$NODE_VERSION" "$NVM_VERSION" "$NVM_COMMIT" "$runtime_root"
    ;;
  apply)
    _require_glibc_x86_64
    mkdir -p "$nvm_root"
    clone_commit https://github.com/nvm-sh/nvm.git "$NVM_COMMIT" "$nvm_version_dir"
    managed_link "$nvm_version_dir" "$nvm_root/current"
    load_nvm
    nvm install "$NODE_VERSION"
    nvm alias default "$NODE_VERSION"
    [[ $(node --version) == "v$NODE_VERSION" ]]
    ;;
  check)
    [[ -d $nvm_version_dir/.git && $(git -C "$nvm_version_dir" rev-parse HEAD) == "$NVM_COMMIT" ]] || exit 1
    [[ -L $nvm_root/current && $(readlink -f -- "$nvm_root/current") == "$nvm_version_dir" ]] || exit 1
    load_nvm
    [[ $(node --version) == "v$NODE_VERSION" ]]
    ;;
  *)
    printf 'Usage: %s plan|apply|check\n' "$0" >&2
    exit 2
    ;;
esac
