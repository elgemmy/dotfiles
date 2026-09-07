# My Ubuntu / Debian setup

My personal Zsh, Vim, Kitty and editor configuration, development runtimes, and custom AppImage/tarball utilities. Ubuntu/Debian on x86_64.

## Install

Run as your normal user with sudo access:

```bash
sudo apt-get update && sudo apt-get install -y git && git clone https://github.com/elgemmy/my-linux-configs.git "$HOME/my-linux-configs" && bash "$HOME/my-linux-configs/install.sh"
```

The default is the complete desktop setup. Existing config conflicts are backed up before linking the saved files. Keep the clone in place: the links point into it.

| What | Installed through |
| --- | --- |
| Node | NVM, using the version in `versions.conf` |
| Rust | rustup, using the toolchain in `versions.conf` |
| Zsh prompt and plugins | Starship, Oh My Zsh and the saved plugin revisions |
| Kitty | Its official upstream binary installer, not apt |
| CLI tools, Python/venv/pipx and fonts | apt |
| AppImage and tarball managers | Your custom `appimage-*` and `tar-*` commands |
| Zsh, Vim, Kitty sessions, VS Code, Cursor, Zed | Your saved configurations and keybindings |

Your shell aliases, helpers, welcome screen, local/work overrides and Kitty daily session remain part of the setup. Editor applications/extensions and login-shell/default-terminal/autostart changes keep their existing separate commands; see `editors/` and `extras/desktop-preferences.sh`.

## Common commands

From the clone:

```bash
bash install.sh --plan                 # preview; no changes
bash install.sh --config-only          # link configs/utilities; skip packages/downloads
bash install.sh --profile developer    # shell, Git, Vim, Node, Rust, Python, app utilities
bash install.sh --profile minimal      # shell, Git, Vim and app utilities
bash doctor.sh                        # read-only installation checks
```

Install/update/remove applications with `appimage-install`, `appimage-update`, `appimage-uninstall`, `tar-install`, `tar-update` and `tar-uninstall`. Their existing arguments and behavior are preserved; examples are in [appimages/README.md](appimages/README.md) and [tarapps/README.md](tarapps/README.md). These commands install the application files you supply.

## Updates and recovery

Run `git pull --ff-only` and `bash install.sh` to apply repo updates. Runtime versions/checksums remain in `versions.conf`; they are the existing saved versions, not a claim to be the newest release. NVM and rustup retain their normal version-switching/update commands. To update the upstream Kitty binary explicitly: `bash modules/kitty.sh update` ([upstream installer](https://sw.kovidgoyal.net/kitty/binary/)).

Keep machine-specific shell settings in `~/.zshrc.local` and `~/.zshrc.work`. Backups and manifests are printed when conflicts are moved, under `${XDG_STATE_HOME:-~/.local/state}/linux-config/backups/`. Remove the setup-managed replacement, then run `tools/restore-config-backup <backup-directory>` to restore saved conflicts. Config deployment rolls back on failure; package/runtime installations are separate.

Component scripts and reference guides remain available. The command above is the normal setup path; you do not need to run each component installer.

Validation: `bash tests/run.sh` tests deployment/backups and plans without installing host packages. Fresh-machine GUI and upstream-download installation still need a native machine test.
