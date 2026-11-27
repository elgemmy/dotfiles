# Installers Contract (`installers/AGENTS.md`)

## Architecture Rules
1. **Data-first package lists:** Define software dependencies in `installers/<distro>/packages/<software>.txt` (one native package per line, `#` comments and blank lines allowed).
2. **Exception-only scripts:** Add `installers/<distro>/<software>.sh` ONLY when native package installation is insufficient (e.g., third-party PPAs/repos, runit service enablement, upstream archive downloads, `.deb` runbook helpers, or delegation to `desktops/<de>/<distro>/install.sh`).
3. **Single dispatcher:** `installers/install-software.sh <software> [--distro <d>] [--plan] [--config-only]` is the unified entry point. If `installers/<distro>/<software>.sh` exists, dispatch to it; otherwise resolve `packages/<software>.txt` through `lib/pkg.sh`, run `installers/shared/<software>.sh` if present, and deploy configs via `lib/deploy.sh`.
4. **Canonical desktop ownership:** Distro `niri.sh` scripts are thin delegators to `desktops/niri/<distro>/install.sh` — never duplicate Niri install logic inside `installers/`.
5. **Unified module names:** Use `zsh` (never `shell`) consistently across `profiles/`, `packages/zsh.txt`, `installers/shared/zsh.sh`, and `configs/manifest.tsv`.

## Distro Adapter Contract (`installers/<distro>/_adapter.sh`)
Every distro adapter MUST define these four Bash functions:
- `pkg_is_installed <pkg>`: Read-only check returning `0` if installed, non-zero otherwise. MUST never invoke `sudo`.
- `pkg_preflight [pkg...]`: Verify required package manager tooling and distro constraints (e.g., non-ostree on Fedora, glibc/arch checks when needed). MUST never invoke `sudo`.
- `pkg_install <pkg...>`: Install missing packages in a single native transaction (no-op returning `0` if called with zero packages). On `deb`, refresh indices and verify every package has a valid `apt-cache policy` candidate before `apt-get install`.
- `pkg_post_install`: Idempotent post-install hook (e.g., `deb` creates `~/.local/bin/{bat,fd}` symlinks for `batcat`/`fdfind` without clobbering regular files; other distros may no-op).

## Safety Guarantees (`--plan` & `--config-only`)
- `--plan`: Strictly read-only. Print intended packages, pinned tools, and config actions; NEVER call `sudo`, package managers, downloads, or filesystem writes.
- `--config-only`: Skip all package installation, `sudo`, and upstream runtime downloads; deploy only matching entries from `configs/manifest.tsv`.
- Pinned upstream installers in `installers/shared/` (`zsh.sh`, `node.sh`, `rust.sh`) MUST:
  - Support `plan | apply | check` subcommands.
  - Install under `runtime_root="$XDG_DATA_HOME/dotfiles"` and verify SHA256 hashes or pinned Git commits from `versions.conf`.
  - Enforce an `x86_64` + glibc guard (`getconf GNU_LIBC_VERSION`) before downloading GNU/Linux binaries so musl systems fail cleanly with `--config-only` guidance.
- `installers/shared/appimages/` and `installers/shared/tarapps/` are opt-in trusted-workflow utilities excluded from all profiles.

## Distro Support Status
- `installers/deb/`: **`[status: verified-live]`** (primary target: Ubuntu 26.04 / Debian).
- `installers/void/`: **`[status: experimental]`** (XBPS port; untested live in this mega-repo).
- `installers/arch/`: **`[status: experimental]`** (pacman port; untested live in this mega-repo).
- `installers/fedora/`: **`[status: experimental]`** (dnf port; untested live in this mega-repo).
- Always label new or untested distro ports `experimental` until verified on a real host or container smoke test.
