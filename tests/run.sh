#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
bash -n "$ROOT/install.sh"
zsh -n "$ROOT/dotfiles/zsh/zshrc"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
# The Work sandbox maps only uid 0. Test a disposable copy with the root
# guard removed; the actual installer continues to reject root users.
if [[ $EUID == 0 ]]; then
  if bash "$ROOT/install.sh" --config-only > "$tmp/root" 2>&1; then exit 1; fi
  grep -q 'run as your normal user' "$tmp/root"
  mkdir "$tmp/repo"
  cp -R "$ROOT/install.sh" "$ROOT/dotfiles" "$ROOT/vim" "$ROOT/git" "$ROOT/kitty" "$ROOT/editors" "$tmp/repo/"
  ROOT="$tmp/repo"
  sed -i '/^\$dry_run || \[\[ \$EUID /d' "$ROOT/install.sh"
fi
export HOME="$tmp/home with spaces" XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state"
mkdir -p "$HOME"
# Preview and argument errors must not write configuration.
bash "$ROOT/install.sh" --desktop --editors --dry-run > "$tmp/plan"
[[ ! -e $HOME/.zshrc && ! -e $XDG_STATE_HOME && ! -e $XDG_CONFIG_HOME ]]
if bash "$ROOT/install.sh" --typo >/dev/null 2>&1; then exit 1; fi
# Conflicting files and dangling links are backed up; local overrides survive.
printf 'original shell\n' > "$HOME/.zshrc"
printf 'export MY_LOCAL_SETTING=yes\n' > "$HOME/.zshrc.local"
ln -s /missing/old-vimrc "$HOME/.vimrc"
bash "$ROOT/install.sh" --config-only --desktop --editors > "$tmp/install"
[[ -f $HOME/.zshrc && ! -L $HOME/.zshrc && ! -L $HOME/.vimrc ]]
cmp "$ROOT/dotfiles/zsh/zshrc" "$HOME/.zshrc"
cmp "$ROOT/editors/cursor/keybindings.json" "$XDG_CONFIG_HOME/Cursor/User/keybindings.json"
backup=$(sed -n 's/^Backup: //p' "$tmp/install")
grep -qx 'original shell' "$backup/${HOME#/}/.zshrc"
[[ $(readlink "$backup/${HOME#/}/.vimrc") == /missing/old-vimrc ]]
grep -qx 'export MY_LOCAL_SETTING=yes' "$HOME/.zshrc.local"
# A second run is a no-op: no new backup, no replaced inode.
inode=$(stat -c %i "$HOME/.zshrc")
bash "$ROOT/install.sh" --config-only --desktop --editors > "$tmp/repeat"
! grep -q '^Backup:' "$tmp/repeat"
[[ $(stat -c %i "$HOME/.zshrc") == "$inode" ]]
# Rerun after a local edit preserves it before applying repo changes.
echo edited > "$HOME/.zshrc"
bash "$ROOT/install.sh" --config-only > "$tmp/edited"
backup=$(sed -n 's/^Backup: //p' "$tmp/edited")
grep -qx edited "$backup/${HOME#/}/.zshrc"
# Actual shell and Vim startup catch bad bindings and missing framework assumptions.
zsh -ic '[[ $MY_LOCAL_SETTING == yes ]] && (( $+aliases[gs] )) && (( ! $+aliases[grep] && ! $+aliases[find] && ! $+aliases[cat] ))' </dev/null
if command -v vim >/dev/null; then
  vim -Nu "$HOME/.vimrc" -n -es -c 'quit'
else
  echo 'SKIP: full Vim unavailable for startup check'
fi
# A package failure must occur before any config changes.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/sudo" <<'EOF'
#!/bin/sh
exit 42
EOF
chmod +x "$tmp/bin/sudo"
before=$(sha256sum "$HOME/.zshrc")
if PATH="$tmp/bin:$PATH" bash "$ROOT/install.sh" > "$tmp/failure" 2>&1; then exit 1; fi
[[ $(sha256sum "$HOME/.zshrc") == "$before" ]]
# Existing directories at file destinations remain intact on failure.
rm "$HOME/.vimrc"
mkdir "$HOME/.vimrc"
echo keep > "$HOME/.vimrc/important"
if bash "$ROOT/install.sh" --config-only > "$tmp/directory" 2>&1; then exit 1; fi
grep -qx keep "$HOME/.vimrc/important"
echo 'PASS: preview, backups, symlink migration, reruns, shell startup and failure handling'
