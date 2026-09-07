#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
find "$ROOT" -path "$ROOT/.git" -prune -o -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n
if command -v shellcheck >/dev/null; then shellcheck -e SC2034,SC2317 "$ROOT/setup.sh" "$ROOT/doctor.sh" "$ROOT/lib/"*.sh; else echo 'SKIP shellcheck unavailable'; fi
for p in minimal developer desktop; do grep -qxF "$(case $p in minimal) echo 'core shell git vim utilities';; developer) echo 'core shell git vim python node rust utilities';; desktop) echo 'core shell git vim python node rust fonts kitty editors utilities';; esac)" "$ROOT/profiles/$p"; done
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
before="$(find "$tmp" -printf '%P\n')"; HOME="$tmp" XDG_STATE_HOME="$tmp/state" "$ROOT/setup.sh" --profile minimal --plan >/dev/null; after="$(find "$tmp" -printf '%P\n')"; [[ $before == "$after" ]]
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data" XDG_STATE_HOME="$tmp/state"; mkdir -p "$HOME"; source "$ROOT/lib/common.sh"; source "$ROOT/lib/deploy.sh"
# A genuinely fresh deployment must link to the repository, then be idempotent.
deployment_mappings vim | deploy_apply >/dev/null
[[ -L $HOME/.vimrc ]]
[[ $(readlink -f "$HOME/.vimrc") == "$ROOT/vim/vimrc" ]]
manifests=$(find "$STATE_DIR/backups" -name manifest.tsv 2>/dev/null | wc -l || true)
deployment_mappings vim | deploy_apply >/dev/null
[[ $(find "$STATE_DIR/backups" -name manifest.tsv 2>/dev/null | wc -l || true) == "$manifests" ]]
# A conflicting target is preserved and replaced.
rm -f "$HOME/.vimrc"
echo original > "$HOME/.vimrc"
deployment_mappings vim | deploy_apply >/dev/null
[[ -L $HOME/.vimrc ]]
[[ $(readlink -f "$HOME/.vimrc") == "$ROOT/vim/vimrc" ]]
grep -Rqx original "$STATE_DIR/backups"
# A failed link operation must not leave a fresh target.
rm -f "$HOME/.vimrc"
ln() { command ln "$@"; return 1; }
export -f ln
if deployment_mappings vim | deploy_apply >/dev/null 2>&1; then exit 1; fi
unset -f ln
[[ ! -e $HOME/.vimrc ]]
# A mid-deployment failure restores the original target.
echo original > "$HOME/.vimrc"; if deployment_mappings vim shell | DEPLOY_FAIL_AFTER=2 deploy_apply >/dev/null 2>&1; then exit 1; fi; grep -qx original "$HOME/.vimrc"
if HOME="$tmp/empty" XDG_STATE_HOME="$tmp/empty-state" "$ROOT/doctor.sh" --profile minimal >/dev/null 2>&1; then echo 'doctor unexpectedly passed' >&2; exit 1; fi
# Assert that the URL remains version-parameterized.
# shellcheck disable=SC2016
grep -Fq 'rustup/archive/$RUSTUP_VERSION/x86_64-unknown-linux-gnu/rustup-init' "$ROOT/modules/rust.sh"
KITTY_BIN="$HOME/.local/bin/kitty"
sed -e "s|^TryExec=.*$|TryExec=$KITTY_BIN|" \
  -e "s|^Exec=.*$|Exec=$KITTY_BIN --class kdev --detach --session $HOME/.config/kitty/sessions/daily.kitty-session|" \
  "$ROOT/kitty/desktop/kdev.desktop" > "$tmp/kdev.desktop"
grep -Fqx "TryExec=$KITTY_BIN" "$tmp/kdev.desktop"
grep -Fqx "Exec=$KITTY_BIN --class kdev --detach --session $HOME/.config/kitty/sessions/daily.kitty-session" "$tmp/kdev.desktop"
# All custom application commands are deployed with the normal profile.
deployment_mappings utilities | deploy_apply >/dev/null
for tool in appimage-install appimage-update appimage-uninstall tar-install tar-update tar-uninstall; do
  [[ -x $HOME/.local/bin/$tool ]]
done
# Config-only traverses the real setup path without invoking packages or runtimes.
# This sandbox maps uid 0 only; relax that guard solely in a disposable copy.
fixture="$tmp/fixture"
mkdir "$fixture"
cp -R "$ROOT/setup.sh" "$ROOT/doctor.sh" "$ROOT/install.sh" "$ROOT/lib" "$ROOT/modules" "$ROOT/profiles" "$ROOT/packages" "$ROOT/versions.conf" "$ROOT/dotfiles" "$ROOT/vim" "$ROOT/git" "$ROOT/kitty" "$ROOT/editors" "$ROOT/appimages" "$ROOT/tarapps" "$fixture/"
if [[ $EUID == 0 ]]; then
  if bash "$ROOT/install.sh" --config-only >/dev/null 2>&1; then echo 'root guard failed' >&2; exit 1; fi
  sed -i '/refusing to run as root/d' "$fixture/lib/common.sh"
fi
mkdir "$tmp/bin"
for cmd in sudo curl; do
  printf '#!/bin/sh\nexit 99\n' > "$tmp/bin/$cmd"; chmod +x "$tmp/bin/$cmd"
done
PATH="$tmp/bin:$PATH" bash "$fixture/install.sh" --config-only > "$tmp/config-only.log"
[[ -L $XDG_CONFIG_HOME/kitty/sessions/daily.kitty-session ]]
[[ -L $HOME/.local/bin/tar-update ]]
! test -d "$XDG_DATA_HOME/linux-config/nvm"
bash "$ROOT/install.sh" --plan > "$tmp/default-plan"
grep -qx 'Profile: desktop' "$tmp/default-plan"
grep -q 'through NVM' "$tmp/default-plan"
grep -q 'through rustup-init' "$tmp/default-plan"
grep -q 'official upstream binary installer' "$tmp/default-plan"
zsh -n "$ROOT/dotfiles/zsh/modules/main.zsh"
echo 'PASS config deployment, rollback, custom commands, runtime plans and config-only setup'
