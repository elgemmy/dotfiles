#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=lib/deploy.sh
source "$ROOT/lib/deploy.sh"
# shellcheck source=lib/pkg.sh
source "$ROOT/lib/pkg.sh"

usage() {
  cat <<'EOF'
Usage: dotfiles.sh <command> [options]

Commands:
  plan      Preview packages, upstream tools, and config actions (zero writes, never runs sudo)
  apply     Install packages/tools (unless --config-only) and apply configs atomically
  check     Verify deployed symlinks, seeded files, and Noctalia config status
  doctor    Full health check: platform, packages, upstream tools, and deployed configs
  restore   Undo a deployment using tools/restore-config-backup [deployment-dir]
  status    Show distro, last profile/modules, latest deployment manifest, and drift check

Options:
  --profile <name>         Load module bundle from profiles/<name>
  --module <name>          Include a module (repeatable)
  --config-only            Skip native packages and upstream tool installers (never runs sudo)
  --distro <name>          Override distro detection (deb|void|arch|fedora)
  --non-interactive        Fail instead of prompting when profile/module is omitted
  --dry-run                Preview restore without modifying files (for restore)
  --plan                   Compatibility flag equivalent to the 'plan' subcommand
  -h, --help               Show this help message
EOF
}

cmd=''
profile=''
distro=''
config_only=false
non_interactive=false
dry_run=false
declare -a cli_modules=()
declare -a positional=()

if (($# > 0)); then
  case "$1" in
    plan|apply|check|doctor|restore|status)
      cmd=$1
      shift
      ;;
  esac
fi

while (($#)); do
  case "$1" in
    --profile)
      (($# >= 2)) || die "--profile requires a value"
      profile=$2
      shift 2
      ;;
    --module)
      (($# >= 2)) || die "--module requires a value"
      validate_module_name "$2"
      cli_modules+=("$2")
      shift 2
      ;;
    --config-only)
      config_only=true
      shift
      ;;
    --distro)
      (($# >= 2)) || die "--distro requires a value"
      distro=$2
      shift 2
      ;;
    --non-interactive)
      non_interactive=true
      shift
      ;;
    --dry-run)
      dry_run=true
      shift
      ;;
    --plan)
      cmd='plan'
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      while (($#)); do
        positional+=("$1")
        shift
      done
      ;;
    -*)
      die "unknown argument: $1"
      ;;
    *)
      positional+=("$1")
      shift
      ;;
  esac
done

if [[ -z $cmd ]]; then
  usage >&2
  exit 2
fi

if [[ $cmd == restore ]]; then
  ((${#positional[@]} <= 1)) || die "restore accepts at most one deployment path"
else
  ((${#positional[@]} == 0)) || die "unexpected argument: ${positional[0]}"
  ! $dry_run || die "--dry-run is only supported for restore; use plan to preview apply"
fi

resolve_distro() {
  if [[ -n $distro ]]; then
    validate_distro "$distro"
    DISTRO="$distro"
  else
    DISTRO="$(detect_distro)"
  fi
}

resolve_modules() {
  local allow_default=${1:-false}
  local -a merged=()
  local -A seen=()
  local m

  if [[ -n $profile ]]; then
    read_profile "$profile"
    for m in "${MODULES[@]}"; do
      if [[ -z ${seen[$m]:-} ]]; then
        seen[$m]=1
        merged+=("$m")
      fi
    done
  fi

  for m in "${cli_modules[@]}"; do
    if [[ -z ${seen[$m]:-} ]]; then
      seen[$m]=1
      merged+=("$m")
    fi
  done

  if ((${#merged[@]} == 0)); then
    if [[ -r $STATE_DIR/last-modules ]]; then
      local saved
      read -r -a saved < "$STATE_DIR/last-modules" || true
      for m in "${saved[@]}"; do
        validate_module_name "$m"
        if [[ -z ${seen[$m]:-} ]]; then
          seen[$m]=1
          merged+=("$m")
        fi
      done
    elif [[ -r $STATE_DIR/last-profile ]]; then
      read -r profile < "$STATE_DIR/last-profile"
      read_profile "$profile"
      merged=("${MODULES[@]}")
    elif [[ $allow_default == true ]]; then
      profile='minimal'
      read_profile "$profile"
      merged=("${MODULES[@]}")
      log_warn "No profile/modules specified and no prior deployment recorded; defaulting to profile '$profile'"
    elif $non_interactive || [[ ! -t 0 ]]; then
      die "specify --profile <name> or --module <name> (required in non-interactive mode)"
    else
      read -r -p 'Profile (minimal/developer/desktop-niri/desktop-gnome) [developer]: ' profile
      profile="${profile:-developer}"
      read_profile "$profile"
      merged=("${MODULES[@]}")
    fi
  fi

  MODULES=("${merged[@]}")
  for m in "${MODULES[@]}"; do
    if [[ -x $ROOT/installers/shared/$m.sh || -x $ROOT/installers/$DISTRO/$m.sh ||
          -d $ROOT/desktops/$m ]] ||
       pkg_file_for_module "$DISTRO" "$m" >/dev/null ||
       awk -F '\t' -v module="$m" '$1 == module {found=1} END {exit !found}' "$(_deploy_manifest_path)"; then
      continue
    fi
    die "unknown module for $DISTRO: $m"
  done
}

cmd_plan() {
  resolve_distro
  resolve_modules false

  printf 'Distro:  %s [%s]\n' "$DISTRO" "$(distro_status "$DISTRO")"
  [[ -z $profile ]] || printf 'Profile: %s\n' "$profile"
  printf 'Modules: %s\n' "${MODULES[*]}"
  printf 'Mode:    %s\n' "$($config_only && echo 'config-only' || echo 'full')"

  if ! $config_only; then
    local -a packages=()
    mapfile -t packages < <(pkg_collect_modules "$DISTRO" "${MODULES[@]}")
    printf 'Native packages (%d): %s\n' "${#packages[@]}" "${packages[*]:-(none)}"
    echo 'Upstream/exception installers:'
    local m any_inst=false
    for m in "${MODULES[@]}"; do
      if [[ -x $ROOT/installers/shared/$m.sh ]]; then
        any_inst=true
        "$ROOT/installers/shared/$m.sh" plan
      fi
      if [[ -x $ROOT/installers/$DISTRO/$m.sh ]]; then
        any_inst=true
        printf '  %s: distro exception script (installers/%s/%s.sh)\n' "$m" "$DISTRO" "$m"
      fi
    done
    $any_inst || echo '  (none)'
  fi

  echo 'Configuration:'
  deploy_entries_for_modules "$DISTRO" "${MODULES[@]}" | deploy_plan
}

cmd_apply() {
  require_non_root
  resolve_distro
  resolve_modules false
  local entries
  entries="$(deploy_entries_for_modules "$DISTRO" "${MODULES[@]}")" || return
  deploy_preflight <<< "$entries"

  printf 'Distro:  %s [%s]\n' "$DISTRO" "$(distro_status "$DISTRO")"
  [[ -z $profile ]] || printf 'Profile: %s\n' "$profile"
  printf 'Modules: %s\n' "${MODULES[*]}"

  if ! $config_only; then
    local -a standard_pkg_modules=() exception_modules=()
    local m
    for m in "${MODULES[@]}"; do
      if [[ -x $ROOT/installers/$DISTRO/$m.sh ]]; then
        exception_modules+=("$m")
      else
        standard_pkg_modules+=("$m")
      fi
    done

    if ((${#standard_pkg_modules[@]} > 0)); then
      pkg_install_transaction "$DISTRO" "${standard_pkg_modules[@]}"
    fi

    for m in "${MODULES[@]}"; do
      if [[ -x $ROOT/installers/shared/$m.sh ]]; then
        "$ROOT/installers/shared/$m.sh" apply
      fi
    done

    # Run niri exception script first when present so its distro repos/PPAs are available
    # to subsequent exception installers (e.g. ghostty on Ubuntu).
    for m in "${exception_modules[@]}"; do
      if [[ $m == niri ]]; then
        DOTFILES_SKIP_DEPLOY=1 DOTFILES_SKIP_CONFIG_DEPLOY=1 "$ROOT/installers/$DISTRO/$m.sh" --distro "$DISTRO"
      fi
    done
    for m in "${exception_modules[@]}"; do
      if [[ $m != niri ]]; then
        DOTFILES_SKIP_DEPLOY=1 DOTFILES_SKIP_CONFIG_DEPLOY=1 "$ROOT/installers/$DISTRO/$m.sh" --distro "$DISTRO"
      fi
    done
  fi

  deploy_apply <<< "$entries"

  mkdir -p -- "$STATE_DIR"
  if [[ -n $profile ]]; then
    printf '%s\n' "$profile" > "$STATE_DIR/last-profile"
  elif ((${#cli_modules[@]} > 0)); then
    rm -f -- "$STATE_DIR/last-profile"
  fi
  printf '%s\n' "${MODULES[*]}" > "$STATE_DIR/last-modules"
  printf '%s\n' "$DISTRO" > "$STATE_DIR/last-distro"
}

cmd_check() {
  resolve_distro
  resolve_modules true
  printf 'Checking configs for distro=%s modules=(%s)\n' "$DISTRO" "${MODULES[*]}"
  deploy_entries_for_modules "$DISTRO" "${MODULES[@]}" | deploy_check
}

cmd_doctor() {
  resolve_distro
  resolve_modules true
  local failures=0

  printf 'OK   [platform] distro=%s [%s] arch=%s\n' "$DISTRO" "$(distro_status "$DISTRO")" "$(uname -m)"

  if ! $config_only; then
    if [[ -r $ROOT/installers/$DISTRO/_adapter.sh ]]; then
      pkg_load_adapter "$DISTRO"
      local -a packages=()
      mapfile -t packages < <(pkg_collect_modules "$DISTRO" "${MODULES[@]}")
      local pkg
      for pkg in "${packages[@]}"; do
        if pkg_is_installed "$pkg"; then
          printf 'OK   [package] %s\n' "$pkg"
        else
          printf 'FAIL [package] missing %s\n' "$pkg"
          failures=$((failures + 1))
        fi
      done
    else
      printf 'FAIL [adapter] missing installers/%s/_adapter.sh\n' "$DISTRO"
      failures=$((failures + 1))
    fi

    local m
    for m in "${MODULES[@]}"; do
      if [[ -x $ROOT/installers/shared/$m.sh ]]; then
        if "$ROOT/installers/shared/$m.sh" check; then
          printf 'OK   [tool] %s\n' "$m"
        else
          printf 'FAIL [tool] %s\n' "$m"
          failures=$((failures + 1))
        fi
      fi
    done

    if [[ " ${MODULES[*]} " == *' vim '* ]] && command -v vim >/dev/null 2>&1; then
      if vim --version 2>/dev/null | grep -q '+clipboard'; then
        printf 'OK   [vim] +clipboard supported\n'
      else
        printf 'FAIL [vim] lacks +clipboard support\n'
        failures=$((failures + 1))
      fi
    fi
  fi

  if ! (deploy_entries_for_modules "$DISTRO" "${MODULES[@]}" | deploy_check); then
    failures=$((failures + 1))
  fi

  if command -v git >/dev/null 2>&1; then
    if ! git config --global user.name >/dev/null 2>&1 || ! git config --global user.email >/dev/null 2>&1; then
      log_warn "Git global identity (user.name/user.email) is incomplete (host-local; not managed by dotfiles)"
    fi
  fi

  ((failures == 0))
}

cmd_restore() {
  local target_dir="${positional[0]:-}"
  if [[ -z $target_dir ]]; then
    if [[ -r $STATE_DIR/last-deployment ]]; then
      read -r target_dir < "$STATE_DIR/last-deployment"
    elif [[ -d $DEPLOYMENTS_DIR ]]; then
      target_dir="$(find "$DEPLOYMENTS_DIR" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1)"
    fi
  fi
  [[ -n $target_dir ]] || die "no deployment directory found to restore; pass a path explicitly"

  local -a args=()
  $dry_run && args+=(--dry-run)
  args+=("$target_dir")
  exec "$ROOT/tools/restore-config-backup" "${args[@]}"
}

cmd_status() {
  resolve_distro
  printf 'Repo:    %s\n' "$ROOT"
  printf 'Distro:  %s [%s]\n' "$DISTRO" "$(distro_status "$DISTRO")"
  if [[ -r $STATE_DIR/last-profile ]]; then
    printf 'Profile: %s\n' "$(<"$STATE_DIR/last-profile")"
  fi
  if [[ -r $STATE_DIR/last-modules ]]; then
    printf 'Modules: %s\n' "$(<"$STATE_DIR/last-modules")"
  fi
  if [[ -r $STATE_DIR/last-deployment ]]; then
    printf 'Latest deployment: %s\n' "$(<"$STATE_DIR/last-deployment")"
  elif [[ -d $DEPLOYMENTS_DIR ]]; then
    local latest
    latest="$(find "$DEPLOYMENTS_DIR" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1 || true)"
    printf 'Latest deployment: %s\n' "${latest:-(none)}"
  else
    printf 'Latest deployment: (none)\n'
  fi

  if [[ -n $profile || ${#cli_modules[@]} -gt 0 || -r $STATE_DIR/last-modules || -r $STATE_DIR/last-profile ]]; then
    resolve_modules true
    echo 'Config drift check:'
    deploy_entries_for_modules "$DISTRO" "${MODULES[@]}" | deploy_check || true
  fi
}

case "$cmd" in
  plan) cmd_plan ;;
  apply) cmd_apply ;;
  check) cmd_check ;;
  doctor) cmd_doctor ;;
  restore) cmd_restore ;;
  status) cmd_status ;;
  *) die "unknown command: $cmd" ;;
esac
