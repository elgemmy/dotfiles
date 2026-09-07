# Ubuntu / Debian dotfiles

My everyday terminal setup: Zsh with Vim keys, completion, suggestions and highlighting; Vim; Git shortcuts; and CLI development tools. Ubuntu and Debian only.

## Install

Run as your normal user on an existing Ubuntu/Debian system with `sudo` access:

```bash
sudo apt-get update && sudo apt-get install -y git && git clone https://github.com/elgemmy/my-linux-configs.git ~/my-linux-configs && bash ~/my-linux-configs/install.sh
```

This installs distro packages for Git, Zsh, Vim, tmux, curl, build tools, jq, ripgrep, fd, bat, fzf, tig, Python/venv/pipx and Node/npm. Packages stay updated through apt. No source builds, plugin manager, or downloaded runtime installers.

Run `zsh` to try it. To use it for future logins: `chsh -s "$(command -v zsh)"`, then log out and back in.

## Options

From the cloned repo (flags can be combined):

| Command | Effect |
| --- | --- |
| `bash install.sh` | Install CLI tools and shell/Vim/Git ignore configs |
| `bash install.sh --desktop` | Also install Kitty and fonts, and copy Kitty settings |
| `bash install.sh --editors` | Also copy saved VS Code, Cursor and Zed settings/keybindings |
| `bash install.sh --config-only` | Copy configs without package installation |
| `bash install.sh --dry-run` | Preview packages and file destinations |

Editor applications and extensions are separate; saved extension lists are in `editors/`. Editor settings replace the corresponding files after backup, so opt in when you want this whole preset.

Need another language? `sudo apt-get install rustc cargo golang-go default-jdk`. Versions come from your distro; add your preferred version manager yourself if a project needs something newer.

## Your settings and backups

Configs are copied, so you can move or delete the clone. Identical files are skipped on reruns. Existing files and symlinks are backed up under `${XDG_STATE_HOME:-~/.local/state}/linux-config/backups/`; each run prints its backup location. The backup mirrors absolute paths, e.g. `home/you/.zshrc`. Copy a saved file back to its original path to restore it. If a directory occupies a file destination, setup stops and asks you to move it aside.

Put machine-specific shell settings in `~/.zshrc.local` or `~/.zshrc.work`; both are loaded and left untouched. Git identity, credentials, existing `core.excludesFile`, login shell, desktop defaults and services are left alone. The Git ignore file uses Git's standard XDG path; an explicit `core.excludesFile` takes precedence.

To update, run `git -C ~/my-linux-configs pull --ff-only` and rerun the installer with your chosen flags. Local edits to managed files are backed up and replaced. Package installs are not undone if a later config copy fails; completed copies can be restored from the printed backup.

The older profile/module installers, app archive managers, repair scripts and pinned runtimes have been removed. An existing installation's downloaded tools remain on disk; this installer does not uninstall them. Move any version-manager initialization you still need into `~/.zshrc.local`.

## Check changes

`bash tests/run.sh` checks syntax and exercises config installs, backups, reruns and failures in temporary directories. It never installs host packages.
