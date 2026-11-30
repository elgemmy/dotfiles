#!/usr/bin/env bash
set -Eeuo pipefail

# Transactional manifest deployment engine.
# Manifest format (configs/manifest.tsv):
#   module<TAB>mode<TAB>source<TAB>target<TAB>distro
#   - mode: symlink | seed
#   - source: repo-relative path (supports ${DISTRO})
#   - target: path (supports $HOME, $XDG_CONFIG_HOME, $XDG_DATA_HOME, $XDG_STATE_HOME, $XDG_CACHE_HOME)
#   - distro: * or comma-separated list (e.g. deb,void,arch,fedora)

_deploy_manifest_path() {
  printf '%s\n' "${MANIFEST_FILE:-$REPO_ROOT/configs/manifest.tsv}"
}

_deploy_expand_src() {
  local val=$1 distro=$2
  val="${val//\$\{DISTRO\}/$distro}"
  val="${val//\$DISTRO/$distro}"
  printf '%s\n' "$val"
}

_deploy_expand_target() {
  local val=$1
  val="${val//\$\{XDG_CONFIG_HOME\}/$XDG_CONFIG_HOME}"
  val="${val//\$XDG_CONFIG_HOME/$XDG_CONFIG_HOME}"
  val="${val//\$\{XDG_DATA_HOME\}/$XDG_DATA_HOME}"
  val="${val//\$XDG_DATA_HOME/$XDG_DATA_HOME}"
  val="${val//\$\{XDG_STATE_HOME\}/$XDG_STATE_HOME}"
  val="${val//\$XDG_STATE_HOME/$XDG_STATE_HOME}"
  val="${val//\$\{XDG_CACHE_HOME\}/$XDG_CACHE_HOME}"
  val="${val//\$XDG_CACHE_HOME/$XDG_CACHE_HOME}"
  val="${val//\$\{HOME\}/$HOME}"
  val="${val//\$HOME/$HOME}"
  printf '%s\n' "$val"
}

_deploy_distro_matches() {
  local spec=$1 distro=$2
  [[ $spec == '*' ]] && return 0
  local item
  local -a parts=()
  IFS=',' read -r -a parts <<< "$spec"
  for item in "${parts[@]}"; do
    item="${item//[[:space:]]/}"
    [[ $item == "$distro" ]] && return 0
  done
  return 1
}

deploy_entries_for_modules() {
  local distro=$1
  shift
  validate_distro "$distro"
  local manifest
  manifest="$(_deploy_manifest_path)"
  [[ -r $manifest ]] || die "missing deployment manifest: $manifest"

  local -A wanted=()
  local m
  for m in "$@"; do
    wanted[$m]=1
  done

  local -A seen_dst=()
  local raw trimmed mod mode src dst dist_spec lineno=0
  while IFS= read -r raw || [[ -n $raw ]]; do
    lineno=$((lineno + 1))
    trimmed="${raw#"${raw%%[![:space:]]*}"}"
    [[ -z $trimmed || $trimmed == \#* ]] && continue

    IFS=$'\t' read -r mod mode src dst dist_spec <<< "$raw"
    [[ -n $mod && -n $mode && -n $src && -n $dst && -n $dist_spec ]] || \
      die "malformed manifest row at $manifest:$lineno (expected 5 tab-separated columns)"
    [[ $mode == symlink || $mode == seed ]] || \
      die "unsupported deploy mode '$mode' at $manifest:$lineno (expected symlink or seed)"

    [[ -n ${wanted[$mod]:-} ]] || continue
    _deploy_distro_matches "$dist_spec" "$distro" || continue

    src="$(_deploy_expand_src "$src" "$distro")"
    dst="$(_deploy_expand_target "$dst")"

    if [[ -n ${seen_dst[$dst]:-} ]]; then
      die "duplicate deployment target in $manifest:$lineno: $dst"
    fi
    seen_dst[$dst]=1
    printf '%s\t%s\t%s\n' "$mode" "$src" "$dst"
  done < "$manifest"
}

_deploy_invalid_niri_seed() {
  local dst=$1
  [[ $dst == "$XDG_CONFIG_HOME/niri/config.kdl" &&
     ( -e $dst || -L $dst ) && ( ! -f $dst || -L $dst ) ]]
}

deploy_plan() {
  local mode src dst abs_src count=0 failures=0
  while IFS=$'\t' read -r mode src dst; do
    [[ -n $mode ]] || continue
    count=$((count + 1))
    if [[ ! -e $REPO_ROOT/$src ]]; then
      printf '  MISSING-SRC [%s] %s (source not found: %s)\n' "$mode" "$dst" "$src"
      failures=$((failures + 1))
      continue
    fi
    case "$mode" in
      symlink)
        abs_src="$(readlink -f -- "$REPO_ROOT/$src")"
        if [[ ! -e $dst && ! -L $dst ]]; then
          printf '  INSTALL  [symlink] %s -> %s\n' "$dst" "$abs_src"
        elif [[ -L $dst ]] && [[ $(readlink -f -- "$dst" 2>/dev/null || true) == "$abs_src" ]]; then
          printf '  NO-OP    [symlink] %s\n' "$dst"
        else
          printf '  CONFLICT [symlink] %s (will be backed up)\n' "$dst"
        fi
        ;;
      seed)
        if [[ ! -e $dst && ! -L $dst ]]; then
          printf '  SEED     [seed]    %s <- %s\n' "$dst" "$src"
        elif _deploy_invalid_niri_seed "$dst"; then
          printf '  INVALID  [seed]    %s (expected a regular file)\n' "$dst"
          failures=$((failures + 1))
        else
          printf '  NO-OP    [seed]    %s (exists; preserved)\n' "$dst"
        fi
        ;;
      *)
        die "unsupported deploy mode in deploy_plan: $mode"
        ;;
    esac
  done
  if ((count == 0)); then
    printf '  (no configuration entries matched)\n'
  fi
  ((failures == 0))
}

deploy_preflight() {
  local mode src dst
  while IFS=$'\t' read -r mode src dst; do
    [[ -n $mode ]] || continue
    [[ -e $REPO_ROOT/$src ]] || die "missing managed source: $REPO_ROOT/$src"
    if [[ $mode == seed ]] && _deploy_invalid_niri_seed "$dst"; then
      die "invalid seeded path (expected a regular file): $dst"
    fi
  done
}

deploy_apply() {
  local -a entries=()
  local line
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    entries+=("$line")
  done

  if ((${#entries[@]} == 0)); then
    return 0
  fi

  local stamp deploy_dir manifest mode src dst abs_src rel hash actions=0
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$$"
  mkdir -p -- "$DEPLOYMENTS_DIR"
  deploy_dir="$(mktemp -d "$DEPLOYMENTS_DIR/$stamp.XXXXXX")"
  manifest="$deploy_dir/manifest.tsv"
  : > "$manifest"

  local -a installed=() moved=()

  _deploy_rollback() {
    local i r_dst r_rel
    for ((i=${#installed[@]}-1; i>=0; i--)); do
      rm -f -- "${installed[i]}"
    done
    for ((i=${#moved[@]}-1; i>=0; i--)); do
      IFS=$'\t' read -r r_dst r_rel <<< "${moved[i]}"
      mkdir -p -- "$(dirname -- "$r_dst")"
      if [[ -e $deploy_dir/$r_rel || -L $deploy_dir/$r_rel ]]; then
        mv -- "$deploy_dir/$r_rel" "$r_dst"
      fi
    done
    rm -rf -- "$deploy_dir"
  }

  trap '_deploy_rollback; echo "Deployment failed; changes rolled back." >&2' ERR

  for line in "${entries[@]}"; do
    IFS=$'\t' read -r mode src dst <<< "$line"
    if [[ ! -e $REPO_ROOT/$src ]]; then
      echo "Missing managed source: $REPO_ROOT/$src" >&2
      _deploy_rollback
      trap - ERR
      return 1
    fi

    case "$mode" in
      symlink)
        abs_src="$(readlink -f -- "$REPO_ROOT/$src")"
        if [[ -L $dst ]] && [[ $(readlink -f -- "$dst" 2>/dev/null || true) == "$abs_src" ]]; then
          continue
        fi
        if [[ -e $dst || -L $dst ]]; then
          rel="files/${dst#/}"
          mkdir -p -- "$deploy_dir/$(dirname -- "$rel")"
          mv -- "$dst" "$deploy_dir/$rel"
          moved+=("$dst"$'\t'"$rel")
          printf 'BACKUP\t%s\t%s\n' "$dst" "$rel" >> "$manifest"
          actions=$((actions + 1))
        fi
        mkdir -p -- "$(dirname -- "$dst")"
        installed+=("$dst")
        if ! ln -s -- "$abs_src" "$dst"; then
          _deploy_rollback
          trap - ERR
          return 1
        fi
        printf 'LINK\t%s\t%s\n' "$abs_src" "$dst" >> "$manifest"
        actions=$((actions + 1))
        ;;
      seed)
        if _deploy_invalid_niri_seed "$dst"; then
          echo "Invalid seeded path (expected a regular file): $dst" >&2
          _deploy_rollback
          trap - ERR
          return 1
        fi
        if [[ -e $dst || -L $dst ]]; then
          continue
        fi
        mkdir -p -- "$(dirname -- "$dst")"
        installed+=("$dst")
        if ! cp -- "$REPO_ROOT/$src" "$dst"; then
          _deploy_rollback
          trap - ERR
          return 1
        fi
        hash="$(sha256_file "$dst")"
        printf 'SEED\t%s\t%s\n' "$hash" "$dst" >> "$manifest"
        actions=$((actions + 1))
        ;;
      *)
        echo "Unsupported deploy mode: $mode" >&2
        _deploy_rollback
        trap - ERR
        return 1
        ;;
    esac

    if [[ ${DEPLOY_FAIL_AFTER:-0} -gt 0 && $actions -ge ${DEPLOY_FAIL_AFTER:-0} ]]; then
      _deploy_rollback
      trap - ERR
      return 1
    fi
  done

  trap - ERR

  if ((actions > 0)); then
    mkdir -p -- "$STATE_DIR"
    printf '%s\n' "$deploy_dir" > "$STATE_DIR/last-deployment"
    printf 'Deployment manifest: %s\n' "$manifest"
  else
    rm -rf -- "$deploy_dir"
  fi
}

deploy_check() {
  local mode src dst abs_src actual failures=0 noctalia_seen=false
  while IFS=$'\t' read -r mode src dst; do
    [[ -n $mode ]] || continue
    if [[ $dst == */noctalia/10-dotfiles.toml ]]; then
      noctalia_seen=true
    fi
    if [[ ! -e $REPO_ROOT/$src ]]; then
      printf 'FAIL [missing-source] %s (source %s not found)\n' "$dst" "$src"
      failures=$((failures + 1))
      continue
    fi
    case "$mode" in
      symlink)
        abs_src="$(readlink -f -- "$REPO_ROOT/$src")"
        if [[ -L $dst ]]; then
          if [[ ! -e $dst ]]; then
            printf 'FAIL [broken-symlink] %s -> %s\n' "$dst" "$(readlink -- "$dst")"
            failures=$((failures + 1))
          else
            actual="$(readlink -f -- "$dst")"
            if [[ $actual == "$abs_src" ]]; then
              printf 'OK   [symlink] %s\n' "$dst"
            else
              printf 'FAIL [wrong-target] %s -> %s (expected %s)\n' "$dst" "$actual" "$abs_src"
              failures=$((failures + 1))
            fi
          fi
        elif [[ -e $dst ]]; then
          printf 'FAIL [replaced-by-file] %s (expected symlink to %s; replaced by regular file/dir)\n' "$dst" "$abs_src"
          failures=$((failures + 1))
        else
          printf 'FAIL [missing-symlink] %s (expected symlink to %s)\n' "$dst" "$abs_src"
          failures=$((failures + 1))
        fi
        ;;
      seed)
        if _deploy_invalid_niri_seed "$dst"; then
          printf 'FAIL [invalid-seed] %s (expected a regular file)\n' "$dst"
          failures=$((failures + 1))
        elif [[ -L $dst && ! -e $dst ]]; then
          printf 'FAIL [broken-seed-link] %s\n' "$dst"
          failures=$((failures + 1))
        elif [[ -e $dst ]]; then
          printf 'OK   [seed] %s\n' "$dst"
        else
          printf 'FAIL [missing-seed] %s\n' "$dst"
          failures=$((failures + 1))
        fi
        ;;
      *)
        printf 'FAIL [invalid-mode] %s (%s)\n' "$dst" "$mode"
        failures=$((failures + 1))
        ;;
    esac
  done

  if ($noctalia_seen || [[ -f $XDG_CONFIG_HOME/noctalia/10-dotfiles.toml ]]) &&
     [[ -x $REPO_ROOT/tools/noctalia-status.py ]] && command -v python3 >/dev/null 2>&1; then
    echo 'Noctalia status:'
    if ! python3 "$REPO_ROOT/tools/noctalia-status.py" \
      --config-dir "$XDG_CONFIG_HOME/noctalia" \
      --state-file "$XDG_STATE_HOME/noctalia/settings.toml"; then
      failures=$((failures + 1))
    fi
  fi

  ((failures == 0))
}
