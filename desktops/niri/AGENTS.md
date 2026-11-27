# Niri Desktop Agent Instructions

Read this before modifying any file under `desktops/niri/` or `~/.config/niri/`.

## Hard Invariants

1. **NEVER symlink `~/.config/niri/config.kdl`.**
   - `config.kdl` MUST remain a tiny **regular file** (deployed via `seed` from `desktops/niri/config.seed.kdl`).
   - **Display Desk line-1 ownership contract:** Display Desk (`elgemmy/display-desk`) checks whether line 1 of `~/.config/niri/config.kdl` is the exact literal `include "<HOME>/.config/niri/display-desk.kdl"\n`. If line 1 differs (including `include optional=true "display-desk.kdl"`), Display Desk prepends a duplicate include and atomically rewrites `config.kdl`, breaking any symlink.
   - `desktops/niri/config.seed.kdl` intentionally omits line 1 so fresh installs validate cleanly before Display Desk is used, and Display Desk prepends line 1 cleanly on its first save.
   - Keeping `config.kdl` as a regular file inside `~/.config/niri/` also guarantees that relative `include` paths resolve inside `~/.config/niri/`.

2. **Respect Niri KDL `include` merge semantics (order matters):**
   - `output` blocks: **first match wins**. Display Desk (line 1) and `local-outputs.kdl` MUST load **before** `shared.kdl`. Never put hardcoded machine `output "..."` blocks inside `shared.kdl`.
   - `binds`: **later conflicting bind wins** (cannot unbind, only override). `local.kdl` MUST load **last**.
   - `spawn-at-startup` and `window-rule`: **accumulate in order** (later includes cannot remove earlier spawns). Put distro-specific spawns only in `<distro>/distro.kdl`. Never re-add `spawn-at-startup "waybar"`.

3. **Version floor (`v26.04+`):**
   - `include optional=true "..."` requires Niri `v26.04+`.
   - On distros shipping an older Niri release, either upgrade Niri or create empty `~/.config/niri/{local-outputs,dictation,local}.kdl` files and remove `optional=true` locally.

4. **Session `PATH` on non-systemd distros (Void):**
   - `overlays/dictation.kdl` and `shared.kdl` spawn binaries via `PATH` (`hex-desktop`, `handy`, `noctalia`, `kitty`) with zero hardcoded home paths.
   - On non-systemd distros (e.g., Void Linux), ensure `$HOME/.local/bin` is exported in Niri's session `PATH` (for example in `~/.profile` or the session launcher) so `spawn "hex-desktop"` resolves.

5. **No secrets or machine-local state in `desktops/niri/`:**
   - Keep monitor serials, GPU `debug { render-drm-device ... }`, and local-only binds (`Mod+P` `window-portal`) in untracked host-local `local-outputs.kdl` and `local.kdl`.

## File Layout

- `config.seed.kdl` — Seeded to `~/.config/niri/config.kdl` (regular file, never overwritten).
- `shared.kdl` — Symlinked to `~/.config/niri/shared.kdl` (cross-distro source of truth).
- `<distro>/distro.kdl` — Symlinked to `~/.config/niri/distro.kdl` (`deb` is `verified-live`; `void`, `arch`, `fedora` are `experimental`).
- `overlays/dictation.kdl` — Optional symlink to `~/.config/niri/dictation.kdl` (Handy + Hex).
- `bin/hex-desktop` — Symlinked to `~/.local/bin/hex-desktop` (terminal-aware Hex paste wrapper).
- `templates/` — Anonymized examples for `local-outputs.kdl` and `local.kdl`.

## Mandatory Verification Gate

- Always validate the composed entry config after any edit:
  ```sh
  niri validate --config ~/.config/niri/config.kdl
  ```
- **Reload caveat:** `niri msg action load-config-file` reloads binds, rules, and outputs, but does **not** re-run `spawn-at-startup` entries. Verify startup changes (such as confirming `waybar` is not spawned) by grepping active includes and checking on the next fresh login.
