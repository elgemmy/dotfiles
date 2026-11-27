# `dotfiles` Repository Agent Contract

## Scope & Precedence
- `agent-fleet` governs global user identity, skills, and memories.
- This `AGENTS.md` governs the `dotfiles` repository layout, deployment invariants, and safety gates.
- Source of truth: `configs/` (distro-agnostic configs + `configs/manifest.tsv`), `desktops/` (compositor/DE configs + distro overlays), `installers/` (distro adapters + package lists), `profiles/`, `guides/`.
- Support matrix: `deb` (Ubuntu/Debian) is `verified-live`; `void`, `arch`, and `fedora` are `experimental`.

## Canonical Commands
```bash
./dotfiles.sh plan --profile <minimal|developer|desktop-niri|desktop-gnome>
./dotfiles.sh apply --profile <profile>           # full install + transactional config deploy
./dotfiles.sh apply --module <mod> --config-only  # config-only deploy (zero sudo/packages)
./dotfiles.sh check                               # read-only drift & Noctalia shadow check
./dotfiles.sh doctor                              # read-only runtime & environment health check
./dotfiles.sh restore <deployment-dir>            # transactional manifest-based undo
./installers/install-software.sh <sw> [--distro <d>] [--plan] [--config-only]
./tools/secret-scan.sh                            # mandatory secret & PII gate
./tests/run.sh                                    # offline syntax, deploy, rollback, and validation suite
```

## Hard Invariants (NEVER-DO)
1. **PUBLIC repository security:** Run `./tools/secret-scan.sh` before every commit and push. NEVER commit:
   - Secrets, tokens, private keys, API keys, `~/.config/zsh/secrets.env`, `~/.zshrc.work`, `.env`, `*.pem`, `*.key`, `credentials.json`, `notification_history.enc`, or swap/undo files (`*.un~`, `*.swp`).
   - Hardcoded user home paths (`/home/<username>`), personal location/address data, Noctalia `[location]` / `[lockscreen_widgets]` / `[wallpaper.*]` sections, employer workspace paths, or editor `remote.SSH.remotePlatform` mappings.
   - Raw unreviewed git history from private repositories (harvest clean reviewed snapshots only, citing source commit SHAs in commit messages).
2. **File-ownership safety:**
   - NEVER symlink `~/.config/niri/config.kdl` (must remain a regular seeded file; Display Desk owns line 1).
   - NEVER symlink `~/.local/state/noctalia/settings.toml` (GUI state file; manage only `~/.config/noctalia/10-dotfiles.toml`).
   - NEVER wholesale-symlink app config directories (`~/.config/niri`, `~/.config/Code/User`, `~/.config/Cursor/User`, `~/.config/zed`). Manage individual files via `configs/manifest.tsv`.
3. **Deployment discipline:**
   - NEVER bypass `--plan` or mutate live `$HOME` configs outside `lib/deploy.sh` (`symlink` or `seed` modes only; no JSONC-mutating merge engine).
   - `--plan` and `--config-only` MUST never call `sudo`, package managers, or network installers.
   - Always persist deployment manifests in `$XDG_STATE_HOME/dotfiles/deployments/` for undoability.
4. **Verification before declaring done:**
   - Run `./tools/secret-scan.sh` and `./tests/run.sh`.
   - For Niri edits, run `niri validate --config <path>`.
   - For Noctalia edits, run `noctalia config validate configs/noctalia/10-dotfiles.toml` (0 warnings).
   - Keep `AGENTS.md` concise (<= 100 lines) and free of personal or employer literals.

## Task Routing Index (Before Editing X, Read Y)
| Area | Read First |
|---|---|
| Niri compositor, KDL includes, Display Desk | `desktops/niri/AGENTS.md` and `guides/display-desk.md` |
| Noctalia shell config, 2-layer shadowing, pruning | `guides/noctalia.md` |
| Distro adapters, package lists, software installers | `installers/AGENTS.md` |
| Handy voice dictation | `guides/handy.md` |
| Hex voice dictation & `hex-desktop` wrapper | `guides/hex.md` |
| Modern CLI tools (`bat`, `fd`, `rg`, `fzf`, `eza`) | `guides/modern-cli-tools.md` |
| Java setup | `guides/java.md` |
| Troubleshooting & recovery | `guides/troubleshooting.md` |

## Optional Local Secret Deny-List
- Host-specific sensitive strings belong ONLY in the untracked `~/.config/dotfiles/secret-scan.local.regex` (`chmod 600`), which `./tools/secret-scan.sh` loads automatically if present. Never store personal or employer strings inside tracked repository files.
