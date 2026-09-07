# My Ubuntu / Debian setup — Stow experiment

The same custom setup, with GNU Stow managing configuration symlinks. NVM, rustup, Starship, Oh My Zsh, upstream Kitty, saved preferences and AppImage/tar utilities are preserved.

## Try it

Use a separate clone so you can compare it with the original setup. On Ubuntu/Debian x86_64, as your normal user with sudo access:

```bash
sudo apt-get update && sudo apt-get install -y git && git clone --branch experiment/ubuntu-stow https://github.com/elgemmy/my-linux-configs.git "$HOME/my-linux-configs-stow" && bash "$HOME/my-linux-configs-stow/install.sh"
```

This installs the complete desktop profile and Stow, runs your existing custom runtime installers, backs up conflicting configs, then links the saved files. Existing links from the other clone are backed up too. Keep this clone in place while using its configs.

Already have your programs installed? Install Stow with `sudo apt-get install stow`, then run `bash ~/my-linux-configs-stow/install.sh --config-only` to try just the config layout.

## Everyday commands

From this clone:

```bash
bash install.sh --plan                 # preview files/packages without changes
bash install.sh --config-only          # back up conflicts and stow configs/utilities
bash install.sh --profile developer    # CLI setup with your custom runtimes
bash install.sh --profile minimal      # shell, Git, Vim and app utilities
bash install.sh --unstow               # remove this clone's config/utility links
bash doctor.sh                        # inspect packages, runtimes and links
```

The default profile is `desktop`. Add `--profile minimal` or `--profile developer` to link or unlink a subset. Unstowing does not uninstall programs, restore backups automatically, or touch unrelated settings.

## How Stow fits

Each package mirrors its destination directory. Editing a linked config edits the version in this repo, ready for `git diff` and a commit.

| Saved file | Linked destination |
| --- | --- |
| `stow/home/vim/.vimrc` | `~/.vimrc` |
| `stow/home/shell/.zshrc` | `~/.zshrc` |
| `stow/home/utilities/.local/bin/tar-install` | `~/.local/bin/tar-install` |
| `stow/config/kitty/kitty/kitty.conf` | `$XDG_CONFIG_HOME/kitty/kitty.conf` |
| `stow/data/kitty/applications/kdev.desktop` | `$XDG_DATA_HOME/applications/kdev.desktop` |

The three roots support both normal and custom XDG paths (`~/.config` and `~/.local/share` by default). Stow uses individual file links with `--no-folding`, so shared editor/config directories stay ordinary directories. Old repo paths such as `vim/vimrc` and `appimages/bin/appimage-install` retain compatibility links where those files existed; the canonical content lives under `stow/`.

You can also use Stow directly. For example, to manage just Vim:

```bash
stow --dir=stow/home --target="$HOME" --no-folding vim
stow --dir=stow/home --target="$HOME" --no-folding --delete vim
```

The wrapper handles profiles and backups. Direct Stow commands refuse conflicting files; avoid `--adopt` here because it replaces repo contents with the machine's files. Details: [GNU Stow manual](https://man.archlinux.org/man/stow.8).

## Updates and switching back

Run `git pull --ff-only` and `bash install.sh --config-only` for config updates. If you plan to delete or rename package files, unstow them first. Your runtime versions remain in `versions.conf`; Stow does not replace their install/update mechanisms. Explicit upstream Kitty update: `bash modules/kitty.sh update`.

Conflicts are preserved under `${XDG_STATE_HOME:-~/.local/state}/linux-config/backups/`; setup prints the backup directory. To return to the old setup:

1. Run `bash install.sh --unstow` from this clone.
2. Run `tools/restore-config-backup <printed-backup-directory>` to restore your previous files/links.

Or rerun the old clone's installer after unstowing. Keep the old clone available if your backup contains links to it. Do not switch branches or remove this clone while its links are active.

Local shell settings in `~/.zshrc.local` and `~/.zshrc.work` remain untouched. A directory or directory symlink blocking a config destination is reported before installation; setup never moves an entire shared directory aside. Configuration failures roll back links created and files moved in that run. Package/runtime changes are separate.

Tests: `bash tests/run.sh` requires GNU Stow and Zsh. It uses real Stow with temporary homes to verify migration, reruns, custom XDG paths, backups, rollback, unlinking and restoration. Upstream runtime downloads and a fresh graphical desktop install are not exercised by those tests.
