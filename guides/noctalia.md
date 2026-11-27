# Noctalia Shell Guide (`v5.6`)

Noctalia (`v5.6.0`) uses a **native 2-layer TOML configuration stack** that cleanly separates portable dotfiles from GUI-mutated machine state.

---

## 1. How the 2-Layer Config Stack Works

1. **Base layer (symlinked from Git):** Noctalia loads every `*.toml` in `~/.config/noctalia/` in lexical order first.
   - This repository deploys `configs/noctalia/10-dotfiles.toml` → `~/.config/noctalia/10-dotfiles.toml`.
   - Noctalia never writes to `~/.config/noctalia/`, so symlinks stay intact permanently.
2. **State overlay (untracked, GUI-owned):** Noctalia then overlays `~/.local/state/noctalia/settings.toml` on top.
   - Noctalia persists GUI edits to `settings.toml` via atomic `rename()`, which would break a symlink. **Never symlink `~/.local/state/noctalia/settings.toml`.**

### What Belongs Where

| Tracked in `configs/noctalia/10-dotfiles.toml` | Strictly Machine-Local (`settings.toml` / state dir) |
| --- | --- |
| `config_version`, `[bar.default]` (borderless pipe-separated layout) | Per-monitor overrides (`[bar.default.monitor.*]`) |
| `[shell]` (overview type-to-launch, 12h clock format) | Location / weather city (`[location]` — **PII, never commit**) |
| `[theme]` (Gruvbox dark, `pure_black_dark = true`) | Lockscreen geometry (`[lockscreen_widgets]`) |
| `[system.monitor]` (2.0s poll intervals) | Wallpaper paths (`[wallpaper.*]`) |
| `[widget.*]` (CPU/GPU/VRAM/RAM/SSD gauges, `sep`, clock, media, network, weather) | Runtime data (`state.toml`, `clipboard/`, `notification_history.enc`, `recently_used.json`) |

---

## 2. Deploy Portable Config

```sh
./dotfiles.sh plan --module noctalia --config-only
./dotfiles.sh apply --module noctalia --config-only
```

---

## 3. Detecting State Shadowing (`tools/noctalia-status.py`)

Because `~/.local/state/noctalia/settings.toml` overlays `10-dotfiles.toml`, any key still present in `settings.toml` takes precedence over Git.

Run the read-only shadow detector (also invoked automatically by `./dotfiles.sh check`):

```sh
./tools/noctalia-status.py
```

Each key from `10-dotfiles.toml` is reported as:
- `active` — controlled cleanly by `10-dotfiles.toml`.
- `redundant-equal` — duplicated in `settings.toml` with the exact same value.
- `overridden-by-state` — intentionally (or accidentally) overridden in `settings.toml`.

---

## 4. Safely Pruning Redundant Keys (`tools/noctalia-prune-state.py`)

State pruning is **strictly opt-in** and defaults to `--dry-run` so GUI choices are never destroyed unexpectedly.

```sh
# 1. Preview redundant equal keys that can be pruned safely
./tools/noctalia-prune-state.py

# 2. Apply pruning (creates a timestamped backup of settings.toml first).
# Stop Noctalia first, or pass --force if you understand in-memory state may write back.
./tools/noctalia-prune-state.py --apply
```

By default, `noctalia-prune-state.py` removes **only** keys whose value already equals `10-dotfiles.toml`, leaving machine-local sections and intentional GUI overrides untouched.

---

## 5. 1080p Compact Bar Preset

For 1080p panels (e.g., laptop `eDP-1` or compact secondary monitors), see the anonymized reference preset in:

- `configs/noctalia/templates/1080p-compact.toml.example`

Copy the `[bar.default.monitor.<OUTPUT>]` block into a host-local file (such as `~/.config/noctalia/20-local-monitors.toml` or let Noctalia store it in `settings.toml`) and replace `<OUTPUT>` with the connector name from `niri msg outputs`.

---

## 6. Re-Enabling `raycursive/niri-displays` (Optional)

The portable `configs/noctalia/10-dotfiles.toml` omits the `"bar"` widget (`raycursive/niri-displays:bar`) by default so `noctalia config validate` passes with **zero warnings** when no plugins are enabled.

If you install and want to use `raycursive/niri-displays`:
1. Enable the plugin in Noctalia (`[plugins] enabled = ["raycursive/niri-displays"]`) or via Noctalia Settings → Plugins.
2. Add a host-local drop-in `~/.config/noctalia/20-plugins.toml` defining `[widget.bar]` (`type = "raycursive/niri-displays:bar"`) and adding `"bar"` to `[bar.default].start`.
3. Re-validate with `noctalia config validate`.

---

## Verify

```sh
# 1. Validate portable TOML (must exit 0 with 0 warnings)
noctalia config validate configs/noctalia/10-dotfiles.toml

# 2. Validate active deployed Noctalia config
noctalia config validate

# 3. Check 2-layer shadow status and symlink health
./tools/noctalia-status.py
./dotfiles.sh check --module noctalia
```
