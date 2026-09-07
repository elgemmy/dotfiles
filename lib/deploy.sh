#!/usr/bin/env bash
set -Eeuo pipefail

stow_target() {
  case "$1" in
    home) printf '%s\n' "$HOME" ;;
    config) printf '%s\n' "$XDG_CONFIG_HOME" ;;
    data) printf '%s\n' "$XDG_DATA_HOME" ;;
  esac
}

# Package layout is the only source-to-target map. No generated configs.
deployment_mappings() {
  local scope module file target
  for scope in home config data; do
    target=$(stow_target "$scope")
    for module in "$@"; do
      [[ -d $REPO_ROOT/stow/$scope/$module ]] || continue
      while IFS= read -r -d '' file; do
        printf '%s\t%s\n' "${file#"$REPO_ROOT/"}" "$target/${file#"$REPO_ROOT/stow/$scope/$module/"}"
      done < <(find "$REPO_ROOT/stow/$scope/$module" -type f -print0 | sort -z)
    done
  done
}

# Compare link paths without resolving compatibility links from the old layout.
stow_link_matches() {
  local src=$1 dst=$2 link
  [[ -L $dst ]] || return 1
  link=$(readlink -- "$dst")
  [[ $link == /* ]] || link="$(dirname -- "$dst")/$link"
  [[ $(realpath -ms -- "$link") == "$REPO_ROOT/$src" ]]
}

deploy_plan() {
  local src dst
  while IFS=$'\t' read -r src dst; do
    if stow_link_matches "$src" "$dst"; then
      printf '  LINKED %s\n' "$dst"
    elif [[ -e $dst || -L $dst ]]; then
      printf '  BACKUP + STOW %s\n' "$dst"
    else
      printf '  STOW %s\n' "$dst"
    fi
  done
}

# Refuse parent-file/folded-directory conflicts; never move a shared directory.
deploy_preflight() {
  local src dst parent target
  for target in "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$STATE_DIR"; do
    [[ $target == /* && $target != / && $target != *$'\n'* && $target != *$'\t'* ]] || die 'home/XDG paths must be absolute directories without tabs or newlines'
  done
  while IFS=$'\t' read -r src dst; do
    parent=$(dirname -- "$dst")
    while [[ $parent != / ]]; do
      [[ ! -L $parent ]] || die "directory symlink at $parent; point XDG paths at its real directory before stowing"
      [[ ! -e $parent || -d $parent ]] || die "file blocks config directory: $parent"
      parent=$(dirname -- "$parent")
    done
    [[ ! -d $dst || -L $dst ]] || die "directory occupies config file: $dst; move it aside first"
  done < <(deployment_mappings "$@")
}

stow_packages() {
  local action=$1 scope target module
  shift
  local -a selected=()
  for scope in home config data; do
    selected=()
    target=$(stow_target "$scope")
    for module in "$@"; do
      [[ ! -d $REPO_ROOT/stow/$scope/$module ]] || selected+=("$module")
    done
    ((${#selected[@]})) || continue
    [[ -d $target ]] || continue
    # Ignore personal .stowrc flags (especially --adopt) for this installer.
    if ! (cd "$REPO_ROOT/stow/$scope" && HOME="$STOW_EMPTY_HOME" stow --dir="$REPO_ROOT/stow/$scope" --target="$target" --no-folding "$action" "${selected[@]}") 2> "$STOW_EMPTY_HOME/output"; then
      cat "$STOW_EMPTY_HOME/output" >&2
      return 1
    fi
    if [[ $action != --simulate ]]; then cat "$STOW_EMPTY_HOME/output" >&2; fi
  done
}

deploy_apply() (
  command -v stow >/dev/null || die 'GNU Stow is required; install it with sudo apt-get install stow'
  deploy_preflight "$@"
  local backup='' manifest='' src dst rel i
  local -a changed_sources=() changed_targets=() moved=()
  STOW_EMPTY_HOME=$(mktemp -d)
  trap 'rm -rf -- "$STOW_EMPTY_HOME"' EXIT
  rollback() {
    for i in "${!changed_targets[@]}"; do
      dst=${changed_targets[i]}
      if stow_link_matches "${changed_sources[i]}" "$dst"; then rm -f -- "$dst"; fi
    done
    for ((i=${#moved[@]}-1; i>=0; i--)); do
      dst=${moved[i]}
      mv -- "$backup/${dst#/}" "$dst"
    done
  }
  trap 'rollback; echo "Stow failed; configuration changes rolled back." >&2' ERR
  while IFS=$'\t' read -r src dst; do
    if stow_link_matches "$src" "$dst"; then continue; fi
    changed_sources+=("$src"); changed_targets+=("$dst")
    if [[ -e $dst || -L $dst ]]; then
      if [[ -z $backup ]]; then
        mkdir -p -- "$STATE_DIR/backups"
        backup=$(mktemp -d "$STATE_DIR/backups/$(date -u +%Y%m%dT%H%M%SZ).XXXXXX")
        manifest="$backup/manifest.tsv"
        printf 'Backup: %s\n' "$backup"
      fi
      rel=${dst#/}
      mkdir -p -- "$backup/$(dirname -- "$rel")"
      mv -- "$dst" "$backup/$rel"
      moved+=("$dst")
      printf 'BACKUP\t%s\t%s\n' "$dst" "$rel" >> "$manifest"
    fi
    mkdir -p -- "$(dirname -- "$dst")"
  done < <(deployment_mappings "$@")
  # All target trees are checked before Stow starts linking any of them.
  stow_packages --simulate "$@"
  stow_packages --stow "$@"
  trap - ERR
)

deploy_remove() (
  command -v stow >/dev/null || die 'GNU Stow is required; install it with sudo apt-get install stow'
  STOW_EMPTY_HOME=$(mktemp -d)
  trap 'rm -rf -- "$STOW_EMPTY_HOME"' EXIT
  stow_packages --delete "$@"
  echo 'Stow links removed. Installed programs and conflict backups are unchanged.'
)
