# `dotfiles` — Modular Multi-Distro Linux Configuration

A single-source-of-truth dotfiles and workstation bootstrap repository for Linux, built around a transactional manifest deployment engine (`symlink` + `seed`), data-driven per-distro package adapters, and agent-readable runbooks.

## Quickstart

```bash
# 1. Always preview first (read-only: zero sudo, writes, or downloads)
./dotfiles.sh plan --profile developer

# 2. Apply a profile (installs native packages, pinned runtimes, then deploys configs atomically)
./dotfiles.sh apply --profile developer

# 3. Deploy configuration files only (no sudo, no package managers)
./dotfiles.sh apply --profile desktop-niri --config-only
./dotfiles.sh apply --module kitty --module ghostty --config-only

# 4. Install or preview a single software module
./installers/install-software.sh ghostty --plan
./installers/install-software.sh handy --config-only

# 5. Audit drift, Noctalia state shadowing, and runtime health (read-only)
./dotfiles.sh check
./dotfiles.sh doctor
```

## Supported Distributions

| Distro | Adapter | Status | Notes |
|---|---|---|---|
| **Ubuntu / Debian** (`deb`) | `installers/deb/_adapter.sh` (`apt`/`dpkg`) | **`verified-live`** | Primary target (verified on Ubuntu 26.04 + Niri + Noctalia) |
| **Void Linux** (`void`) | `installers/void/_adapter.sh` (`xbps`) | `experimental` | XBPS packages, runit Niri overlay, glibc guard for upstream binaries |
| **Arch Linux** (`arch`) | `installers/arch/_adapter.sh` (`pacman`) | `experimental` | Full sync (`pacman -Syu --needed`), native package lists |
| **Fedora** (`fedora`) | `installers/fedora/_adapter.sh` (`dnf`/`rpm`) | `experimental` | Traditional Fedora (`dnf`); Atomic/ostree supports `--config-only` |

## Profiles

- **`minimal`**: `core zsh git vim`
- **`developer`**: `core zsh git vim python node rust`
- **`desktop-niri`**: `core zsh git vim python node rust fonts kitty ghostty editors noctalia niri`
- **`desktop-gnome`**: `core zsh git vim python node rust fonts kitty ghostty editors gnome`

Optional extras (excluded from profiles by default):
- `java`, `go`, `handy`, `hex` via `./installers/install-software.sh <name>`
- `installers/shared/appimages/` and `installers/shared/tarapps/` (opt-in trusted-workflow utilities for AppImages and `/opt` tarballs)

## Architecture Overview

```text
dotfiles/
├── dotfiles.sh          # Primary CLI: plan | apply | check | doctor | restore | status
├── versions.conf        # Pinned upstream commits & SHA256 hashes (OMZ, Starship, NVM/Node, Rust)
├── lib/                 # common.sh, deploy.sh, download.sh, pkg.sh
├── configs/             # Distro-agnostic single source of truth + configs/manifest.tsv
├── desktops/            # Niri (shared + distro overlays + Display Desk stub), GNOME, Hyprland ref
├── installers/          # Generic dispatcher, shared pinned tools, per-distro adapters & packages
├── profiles/            # Composable module bundles
├── guides/              # Human & agent runbooks (Handy, Hex, Noctalia, Display Desk, CLI, Java)
├── tools/               # restore-config-backup, secret-scan.sh, noctalia-status.py, editor-diff.py
└── tests/               # Offline verification suite & container smoke runner
```

## Safety, Drift Detection & Rollback

- **Two deployment modes only (`lib/deploy.sh`)**:
  - `symlink`: explicit per-file symlinks from `$HOME` into this clone (no directory folding; unmanaged sibling files are never touched).
  - `seed`: copy-if-missing for host-owned or app-mutated files (`~/.gitconfig`, `~/.zshrc.local`, `~/.config/niri/config.kdl`, editor `settings.json`).
- **Atomic conflict backups & persistent manifests**: Every `apply` that modifies files writes a timestamped manifest to `$XDG_STATE_HOME/dotfiles/deployments/<timestamp>/manifest.tsv` recording absolute link targets, seed checksums, and conflict backups. Mid-run errors roll back automatically.
- **Safe undo**:
  ```bash
  ./dotfiles.sh restore --dry-run <deployment-dir>
  ./dotfiles.sh restore <deployment-dir>
  ```
  `tools/restore-config-backup` replays the manifest in reverse, verifying symlink targets and seed checksums so post-deploy user edits are preserved rather than clobbered.
- **Noctalia & Editors**:
  - Noctalia uses a 2-layer stack (`~/.config/noctalia/10-dotfiles.toml` base + machine-local `~/.local/state/noctalia/settings.toml`). Audit overrides with `tools/noctalia-status.py` and optionally clean identical redundant keys with `tools/noctalia-prune-state.py --dry-run`.
  - Compare curated portable editor settings against live VS Code / Cursor / Zed configs with `tools/editor-diff.py`.
- **Public-repo secret & PII gate**: Always run `./tools/secret-scan.sh` and `./tests/run.sh` before committing or pushing. Host-specific deny patterns can be added to the untracked `~/.config/dotfiles/secret-scan.local.regex` (`chmod 600`).

## Attribution & Harvested Distro Snapshots

This repository evolved from `elgemmy/my-linux-configs` (`pre-revamp-backup`) and incorporates clean, reviewed snapshots (no private git history merged) harvested from:
- `elgemmy/void-linux-niri-backup` (`main` Niri overlay + PR #2 XBPS setup, `298136023d0ef8708f19fa9d2124f0f590c9c57c`)
- `elgemmy/dotfiles-arch` (PR #1 Arch setup, `fb36e8912869b800176ec9fb077b7d30157ca032`)
- `elgemmy/dotfiled-fedora` (PR #1 Fedora setup, `392600b4c0507c0b9c09c55745ff1f5f29fc708f`)
- `elgemmy/zed-config-backup` (reviewed Zed `keymap.json` and sanitized `tasks.json`)
