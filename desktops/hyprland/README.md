# Hyprland Desktop (Future Seed)

Hyprland is not currently the active Wayland compositor in this repository (Niri is the primary desktop under `desktops/niri/`).

## Migration Seed

Historical Hyprland configs (`hyprland.conf`, `UserConfigs/`, `UserScripts/`, `animations/`, `hyprlock*.conf`, `hypridle.conf`) are preserved in the archived private repository:

- `elgemmy/hyprland-config-backup`

## Planned Structure (When Needed)

If migrating back to Hyprland later, follow the same single-source-of-truth layout used by `desktops/niri/`:

- `desktops/hyprland/AGENTS.md` — Hyprland invariants and verification commands.
- `desktops/hyprland/shared/` — Cross-distro Hyprland config fragments.
- `desktops/hyprland/{deb,arch,void,fedora}/` — Distro overlays, package lists, and installers.
- Keep machine-specific monitor definitions and local scripts untracked on the host.
