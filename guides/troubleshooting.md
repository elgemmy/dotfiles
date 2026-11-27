# Troubleshooting Guide

Common issues, diagnostics, and safe recovery steps for this modular dotfiles repository.

---

## 1. First Step: Run Built-In Diagnostics

Before manually editing files, inspect drift, symlinks, and runtime health:

```sh
./dotfiles.sh check
./dotfiles.sh doctor
```

To preview what a re-deploy would touch without changing anything:

```sh
./dotfiles.sh plan --profile desktop-niri --config-only
```

---

## 2. Rolling Back a Deployment

Every `./dotfiles.sh apply` writes a persistent deployment manifest under `$XDG_STATE_HOME/dotfiles/deployments/<timestamp>/manifest.tsv`.

```sh
# Preview rollback safely (does not modify files)
./tools/restore-config-backup --dry-run <path-to-deployment-dir>

# Restore previous backed-up files and remove verified links
# (preserves any files you manually edited or replaced after deploy)
./tools/restore-config-backup <path-to-deployment-dir>
```

---

## 3. Permission Denied Errors

Usually caused by running a command as `root` inside `$HOME` (e.g., `sudo vim`) or missing execute bits on scripts.

```sh
# Restore ownership on user config files
sudo chown -R "$USER:$USER" ~/.vimrc ~/.config/ ~/.local/state/dotfiles/ ~/.zshrc 2>/dev/null || true

# Ensure primary CLI and installers are executable
chmod +x ./dotfiles.sh ./tools/restore-config-backup ./tools/secret-scan.sh
```

Never run `./dotfiles.sh` or any `install.sh` with `sudo` — scripts refuse root and invoke `sudo` only for package-manager calls.

---

## 4. Niri & Display Desk Issues

- **Config fails to reload / validate:**
  Run `niri validate --config ~/.config/niri/config.kdl` to see the exact file and line.
- **Duplicate Display Desk include or broken symlink:**
  `~/.config/niri/config.kdl` MUST be a regular file (seeded from `desktops/niri/config.seed.kdl`), never a symlink. See `desktops/niri/AGENTS.md` and `guides/display-desk.md`.
- **`include optional=true` parse error:**
  Requires Niri `v26.04+`. Upgrade Niri or create empty `~/.config/niri/{local-outputs,dictation,local}.kdl` files locally.
- **`spawn-at-startup` changes did not take effect after reload:**
  `niri msg action load-config-file` does not re-run `spawn-at-startup`. Log out and back in to test startup commands.
- **`hex-desktop` not found on Void Linux / non-systemd distros:**
  Ensure `$HOME/.local/bin` is exported in Niri's session `PATH` (e.g. `~/.profile`).

---

## 5. Noctalia Settings Not Taking Effect

Noctalia overlays `~/.local/state/noctalia/settings.toml` on top of `~/.config/noctalia/10-dotfiles.toml`. If a change in `10-dotfiles.toml` does not appear, `settings.toml` is likely shadowing that key:

```sh
./tools/noctalia-status.py
# Preview safe pruning of redundant equal keys:
./tools/noctalia-prune-state.py
```

See `guides/noctalia.md` for details.

---

## 6. Zsh & Oh-My-Zsh Issues

`configs/zsh/modules/main.zsh` resolves `ZSH` in fallback order:
1. `$XDG_DATA_HOME/dotfiles/oh-my-zsh/current`
2. `$XDG_DATA_HOME/linux-config/oh-my-zsh/current`
3. `$HOME/.oh-my-zsh`

Check that Zsh loads both Oh-My-Zsh and Starship cleanly:

```sh
zsh -i -c '[[ -n ${ZSH:-} && -d $ZSH ]] && (( $+functions[omz] )) && command -v starship >/dev/null && echo "Zsh OK"'
```

If host-specific helpers are missing, confirm `~/.zshrc.local` exists and has no syntax errors (`zsh -n ~/.zshrc.local`).

---

## 7. Fonts & Terminal Issues

```sh
# Rebuild font cache and check installed Nerd / JetBrains / Fira fonts
fc-cache -f
fc-list | grep -iE 'jetbrains|fira'
```

- **Kitty / Ghostty shows wrong font:** restart all instances of the terminal after `fc-cache -f`.
- **Void Linux JetBrains Mono:** Void's `installers/void/fonts.sh` installs JetBrains Mono upstream because it is not packaged in XBPS.

---

## 8. Vim Clipboard & Git Issues

- **Vim clipboard not working:** verify `vim --version | grep '+clipboard'`. On Debian/Ubuntu, ensure `vim-gtk3` and `wl-clipboard` / `xclip` are installed.
- **Git ignoring global ignore file:** check `git config --global --get core.excludesFile`. If it points to an old path, unset it (`git config --global --unset core.excludesFile`) so Git natively reads `$XDG_CONFIG_HOME/git/ignore`.
- **GitHub HTTPS credential prompts:** prefer SSH remotes (`git@github.com:<user>/<repo>.git`) or authenticate with `gh auth login`. This repo intentionally does not hardcode a Git credential helper.

---

## Verify

```sh
# Run non-destructive repository checks
./dotfiles.sh check
./tools/secret-scan.sh
./tests/run.sh
```
