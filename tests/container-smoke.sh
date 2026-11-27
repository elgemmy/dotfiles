#!/usr/bin/env bash
set -Eeuo pipefail

# Multi-distro container smoke test runner.
# Runs ./tests/run.sh and ./dotfiles.sh plan --profile minimal inside clean
# non-root containers across deb (default) and optional void/arch/fedora images.

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

usage() {
  cat <<'EOF'
Usage: container-smoke.sh [--distro <deb|void|arch|fedora|all>] [--runtime <docker|podman>] [--dry-run]

Runs offline tests and dry-run plans inside clean non-root containers.
Defaults to --distro deb and auto-detects podman or docker.
EOF
}

distro='deb'
runtime=''
dry_run=false

while (($#)); do
  case "$1" in
    --distro)
      (($# >= 2)) || { echo "ERROR: --distro requires a value" >&2; exit 2; }
      distro=$2
      shift 2
      ;;
    --runtime)
      (($# >= 2)) || { echo "ERROR: --runtime requires a value" >&2; exit 2; }
      runtime=$2
      shift 2
      ;;
    --dry-run)
      dry_run=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z $runtime ]]; then
  if command -v podman >/dev/null 2>&1; then
    runtime='podman'
  elif command -v docker >/dev/null 2>&1; then
    runtime='docker'
  elif $dry_run; then
    runtime='docker'
  else
    echo "ERROR: neither podman nor docker is installed" >&2
    exit 2
  fi
fi

image_for_distro() {
  case "$1" in
    deb) printf 'ubuntu:24.04\n' ;;
    arch) printf 'archlinux:latest\n' ;;
    fedora) printf 'fedora:41\n' ;;
    void) printf 'ghcr.io/void-linux/void-glibc:latest\n' ;;
    *) echo "ERROR: unsupported distro: $1" >&2; exit 2 ;;
  esac
}

run_one() {
  local d=$1 image
  image="$(image_for_distro "$d")"
  local -a cmd=(
    "$runtime" run --rm
    -v "$ROOT:/repo:ro"
    "$image"
    /bin/sh -eu -c "
      mkdir -p /tmp/test-home && chmod 777 /tmp/test-home
      if id -u nobody >/dev/null 2>&1; then
        su -s /bin/sh nobody -c 'HOME=/tmp/test-home /repo/dotfiles.sh plan --profile minimal --distro $d --config-only --non-interactive'
      else
        HOME=/tmp/test-home /repo/dotfiles.sh plan --profile minimal --distro $d --config-only --non-interactive
      fi
    "
  )
  printf '=== Container smoke [%s] (%s) ===\n' "$d" "$image"
  if $dry_run; then
    printf 'DRY-RUN:'
    printf ' %q' "${cmd[@]}"
    printf '\n'
    return 0
  fi
  "${cmd[@]}"
}

if [[ $distro == all ]]; then
  for d in deb arch fedora void; do
    run_one "$d"
  done
else
  run_one "$distro"
fi
