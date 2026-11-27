# Display Desk Guide (Niri Monitor Profile Manager)

**Display Desk** ([`elgemmy/display-desk`](https://github.com/elgemmy/display-desk)) is a standalone native GTK4/libadwaita display arrangement and hotplug profile manager for Niri. It stays an independent repository and integrates cleanly with this dotfiles layout.

---

## 1. Install

### Option A: `.deb` Package (Recommended on Ubuntu 24.04+)

Download `display-desk_*.deb` from [GitHub Releases](https://github.com/elgemmy/display-desk/releases/latest) and install:

```sh
sudo apt-get install -y ./display-desk_*.deb
```

### Option B: From Source (User Install, No `sudo`)

```sh
sudo apt-get install -y python3 python3-gi gir1.2-gtk-4.0 gir1.2-adw-1
git clone https://github.com/elgemmy/display-desk.git
cd display-desk
/usr/bin/python3 install.py
```

*(When switching from a source install to the `.deb`, run `/usr/bin/python3 install.py --uninstall` first so `~/.local/bin/display-desk` does not shadow the packaged binary.)*

---

## 2. Line-1 Ownership Contract (CRITICAL)

Display Desk manages monitor outputs by writing `~/.config/niri/display-desk.kdl` and ensuring line 1 of `~/.config/niri/config.kdl` is the exact absolute include line:

```kdl
include "/home/<user>/.config/niri/display-desk.kdl"
```

**Why `~/.config/niri/config.kdl` MUST stay a regular seeded file (NEVER symlinked):**

1. Display Desk's backend checks whether `config.kdl` starts with the exact literal `include "<HOME>/.config/niri/display-desk.kdl"\n`.
2. If line 1 is anything else — including `include optional=true "display-desk.kdl"` — Display Desk prepends its own absolute include line and writes the file with an **atomic rename**, which **replaces a symlink with a regular file** and creates duplicate includes.
3. This repo seeds `~/.config/niri/config.kdl` from `desktops/niri/config.seed.kdl` (without line 1). On Display Desk's first **Test & save**, it prepends line 1 cleanly while all sibling symlinks (`shared.kdl`, `distro.kdl`, `dictation.kdl`) stay untouched.
4. Because Niri's first matching `output` block wins, Display Desk on line 1 automatically overrides any fallback outputs in `local-outputs.kdl`.

---

## 3. Host-Local Data (Never Commit to Dotfiles)

Display Desk stores machine-specific serials and desk layouts locally only:

| Path | Purpose |
| --- | --- |
| `~/.config/niri/display-desk.kdl` | Active saved monitor outputs (line 1 of `config.kdl`) |
| `~/.config/display-desk/profiles.json` | Saved desk profiles and monitor serials |
| `~/.config/display-desk/backups/` | Automatic pre-save backups of `~/.config/niri/config.kdl` |
| `~/.local/state/display-desk/` | Preview watchdog recovery data and watcher locks |

Never copy these files into a public dotfiles repository.

---

## 4. Backup & Verify Round-Trip Procedure

Before making major Niri layout changes, verify that Display Desk and dotfiles coexist cleanly:

1. Back up `~/.config/niri/config.kdl` and `~/.config/niri/display-desk.kdl` (Display Desk also creates automatic backups under `~/.config/display-desk/backups/`).
2. Open `display-desk`, make a minor change or re-save an existing desk profile with **Test & save**, and confirm within 20 seconds.
3. Verify line 1 of `~/.config/niri/config.kdl` has no duplicate include, `config.kdl` is a regular file, and `shared.kdl` / `distro.kdl` remain symlinks.

---

## Verify

```sh
# 1. Confirm Display Desk is installed
command -v display-desk

# 2. Confirm config.kdl is a regular file (NOT a symlink) and line 1 is clean
test -f ~/.config/niri/config.kdl && test ! -L ~/.config/niri/config.kdl && echo "config.kdl regular file OK"
head -n 6 ~/.config/niri/config.kdl

# 3. Confirm managed Niri fragments remain intact symlinks
ls -la ~/.config/niri/shared.kdl ~/.config/niri/distro.kdl

# 4. Validate the full composed Niri configuration
niri validate --config ~/.config/niri/config.kdl
```
