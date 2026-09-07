#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
command -v stow >/dev/null || { echo 'Tests require real GNU Stow: sudo apt-get install stow' >&2; exit 1; }
find "$ROOT" -path "$ROOT/.git" -prune -o -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n
zsh -n "$ROOT/stow/config/shell/zsh/modules/main.zsh"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home with spaces" XDG_CONFIG_HOME="$tmp/xdg config" XDG_DATA_HOME="$tmp/xdg data" XDG_STATE_HOME="$tmp/state"
mkdir -p "$HOME"
source "$ROOT/lib/common.sh"
source "$ROOT/lib/deploy.sh"
# A preview works before Stow's targets exist and creates nothing.
bash "$ROOT/install.sh" --plan > "$tmp/plan"
[[ ! -e $XDG_CONFIG_HOME && ! -e $XDG_STATE_HOME ]]
grep -qx 'Profile: desktop' "$tmp/plan"
grep -q 'through NVM' "$tmp/plan"
grep -q 'through rustup-init' "$tmp/plan"
# Fresh deployment uses the real Stow and leaves shared directories unfolded.
mkdir -p "$XDG_CONFIG_HOME/Code/User"
echo untouched > "$XDG_CONFIG_HOME/Code/User/unmanaged.json"
echo local > "$HOME/.zshrc.local"
echo work > "$HOME/.zshrc.work"
deploy_apply shell vim git kitty editors utilities > "$tmp/install"
while IFS=$'\t' read -r src dst; do stow_link_matches "$src" "$dst"; done < <(deployment_mappings shell vim git kitty editors utilities)
[[ ! -L $XDG_CONFIG_HOME/Code && ! -L $XDG_CONFIG_HOME/Code/User && ! -L $HOME/.local/bin ]]
[[ -x $HOME/.local/bin/tar-update ]]
[[ -x $HOME/.local/bin/appimage-install ]]
[[ $(readlink "$HOME/.vimrc") != /* ]]
grep -qx untouched "$XDG_CONFIG_HOME/Code/User/unmanaged.json"
# Reruns neither replace links nor create conflict backups.
inode=$(stat -c %i "$HOME/.vimrc")
deploy_apply shell vim git kitty editors utilities > "$tmp/rerun"
[[ $(stat -c %i "$HOME/.vimrc") == "$inode" ]]
[[ ! -e $STATE_DIR/backups ]]
# Migrate an old absolute repo link and a regular config without changing source.
rm "$HOME/.vimrc" "$HOME/.zshrc"
ln -s "$ROOT/vim/vimrc" "$HOME/.vimrc"
echo original > "$HOME/.zshrc"
source_hash=$(sha256sum "$ROOT/stow/home/shell/.zshrc")
# Dangerous personal Stow options must not apply to this setup.
echo --adopt > "$HOME/.stowrc"
echo '.*' > "$HOME/.stow-global-ignore"
deploy_apply shell vim > "$tmp/migration"
backup=$(sed -n 's/^Backup: //p' "$tmp/migration")
grep -qx original "$backup/${HOME#/}/.zshrc"
[[ $(readlink "$backup/${HOME#/}/.vimrc") == "$ROOT/vim/vimrc" ]]
[[ $(sha256sum "$ROOT/stow/home/shell/.zshrc") == "$source_hash" ]]
stow_link_matches stow/home/vim/.vimrc "$HOME/.vimrc"
# Unstow removes only this repo's links, leaves personal settings and installed tools.
echo runtime > "$HOME/.local/bin/node"
deploy_remove shell vim git kitty editors utilities > "$tmp/remove"
[[ ! -L $HOME/.vimrc && ! -e $HOME/.vimrc ]]
[[ ! -e $HOME/.local/bin/tar-update ]]
grep -qx runtime "$HOME/.local/bin/node"
grep -qx untouched "$XDG_CONFIG_HOME/Code/User/unmanaged.json"
grep -qx local "$HOME/.zshrc.local"
grep -qx work "$HOME/.zshrc.work"
"$ROOT/tools/restore-config-backup" "$backup" > "$tmp/restore"
grep -qx original "$HOME/.zshrc"
[[ $(readlink "$HOME/.vimrc") == "$ROOT/vim/vimrc" ]]
# An application failure after one target tree was linked must restore conflicts.
real_stow=$(command -v stow)
stow() {
  if [[ $* == *'--stow'* && $* == *'/stow/config'* ]]; then return 77; fi
  "$real_stow" "$@"
}
# Use a child shell so errexit remains enabled inside the deployment function.
export -f stow
export real_stow REPO_ROOT STATE_DIR XDG_CONFIG_HOME XDG_DATA_HOME
if bash -c 'source "$REPO_ROOT/lib/common.sh"; source "$REPO_ROOT/lib/deploy.sh"; deploy_apply shell vim kitty' > "$tmp/failure" 2>&1; then exit 1; fi
unset -f stow
grep -qx original "$HOME/.zshrc"
[[ $(readlink "$HOME/.vimrc") == "$ROOT/vim/vimrc" ]]
[[ ! -e $XDG_CONFIG_HOME/kitty/kitty.conf ]]
# A shared directory symlink is not moved or traversed.
mkdir -p "$tmp/external"
rmdir "$XDG_CONFIG_HOME/zsh/modules" "$XDG_CONFIG_HOME/zsh" 2>/dev/null || true
ln -sT "$tmp/external" "$XDG_CONFIG_HOME/zsh"
if bash -c 'source "$REPO_ROOT/lib/common.sh"; source "$REPO_ROOT/lib/deploy.sh"; deploy_apply shell' > "$tmp/parent-conflict" 2>&1; then exit 1; fi
[[ -L $XDG_CONFIG_HOME/zsh && ! -e $tmp/external/modules ]]
rm "$XDG_CONFIG_HOME/zsh"
# Exercise config-only + unstow via the actual installer, with no downloads/sudo.
fixture="$tmp/repo with spaces"
mkdir "$fixture"
cp -R "$ROOT/setup.sh" "$ROOT/install.sh" "$ROOT/doctor.sh" "$ROOT/lib" "$ROOT/modules" "$ROOT/profiles" "$ROOT/packages" "$ROOT/versions.conf" "$ROOT/stow" "$fixture/"
if [[ $EUID == 0 ]]; then
  if bash "$ROOT/install.sh" --config-only >/dev/null 2>&1; then exit 1; fi
  sed -i '/refusing to run as root/d' "$fixture/lib/common.sh"
fi
mkdir "$tmp/bin"
for cmd in sudo curl; do printf '#!/bin/sh\nexit 99\n' > "$tmp/bin/$cmd"; chmod +x "$tmp/bin/$cmd"; done
PATH="$tmp/bin:$PATH" bash "$fixture/install.sh" --config-only > "$tmp/config-only"
[[ -L $HOME/.local/bin/appimage-update && -L $XDG_CONFIG_HOME/kitty/sessions/daily.kitty-session ]]
PATH="$tmp/bin:$PATH" bash "$fixture/install.sh" --unstow > "$tmp/unstow"
[[ ! -e $HOME/.local/bin/appimage-update && ! -e $HOME/.vimrc ]]
echo 'PASS: real Stow install, migration, idempotency, XDG paths, rollback, isolation, unstow and recovery'
