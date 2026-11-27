# Hex Voice Dictation Guide (`3.3.0-1`)

Local, observable voice dictation on Linux/Wayland using **Hex** (`3.3.0-1`), scriptable CLI configuration, shared Parakeet GGUF weights, and the tracked `hex-desktop` terminal-aware Niri wrapper.

> **Note:** Hex stores mutable app state in `~/.local/share/hex/settings.json` and `history.json`. **Never** symlink `settings.json` into Git — configure Hex reproducibly via the `hex` CLI commands below.

---

## 1. Prerequisites

Install Wayland paste and Vulkan packages:

```sh
# Debian / Ubuntu
sudo apt-get install -y wtype wl-clipboard xdg-utils mesa-vulkan-drivers
# Or via the repo installer:
./installers/install-software.sh hex
```

On Arch, Void, or Fedora, install `wtype`, `wl-clipboard`, `xdg-utils`, and Vulkan drivers using the native package manager.

---

## 2. Install & Autostart Hex

- **Debian / Ubuntu:** Download the Linux `.deb` from `https://anoma.ly/hex` and install:
  ```sh
  sudo apt-get install -y ./hex_*.deb
  ```
  Installs `/usr/bin/hex` and `/usr/lib/systemd/user/hex.service`.
- **Autostart:** Hex uses XDG autostart at `~/.config/autostart/anomaly.hex.desktop` (`Exec=/usr/bin/hex start`), serving control commands over `~/.local/share/hex/service.sock`. You can also enable Launch at Login via:
  ```sh
  hex start
  hex launch-at-login on
  ```
  *(Alternatively on systemd distros, you can run the headless unit with `systemctl --user enable --now hex.service`, but do not enable both XDG autostart and the systemd user unit simultaneously.)*

---

## 3. Shared Parakeet Model Discovery

Hex uses the **`parakeet_unified_en`** model (`parakeet-unified-en-0.6b-Q8_0.gguf`, ~698 MB).

- If **Handy** has already downloaded `parakeet-unified-en-0.6b-Q8_0.gguf` into `~/.cache/huggingface/hub/models--handy-computer--*`, Hex automatically discovers it and writes a lightweight pointer at `~/.local/share/hex/models/found/parakeet_unified_en.json` with **zero duplicate download**.
- Otherwise, download and select it directly with the CLI:

```sh
hex model list
# If already discovered/installed:
hex model use parakeet_unified_en
# Or download + switch in one command:
hex model install parakeet_unified_en
```

---

## 4. Scriptable CLI Configuration

Because `hex` supports full CLI settings control over its running daemon socket, you can reproduce all portable settings cleanly without hand-editing `~/.local/share/hex/settings.json`:

```sh
# Ensure Hex daemon is running
hex start

# Core audio, UX, and retention settings
hex settings set avoid_bluetooth_microphone on
hex settings set recording_audio_behavior duck
hex settings set recording_duck_volume 0.2
hex settings set sound_effects on
hex settings set sound_theme classic
hex settings set sound_effect_volume 0.5
hex settings set indicator_position bottom
hex settings set history_retention week
hex settings set enable_on_launch on

# Screen capture & meetings
hex settings set capture.enabled on
hex settings set capture.hotkey f9
hex settings set meetings.enabled off

# Labs features
hex labs on live_text
hex labs on playground
hex labs on spoken_formatting
hex labs on filler_words
hex labs on spoken_symbols

# Custom vocabulary example
hex vocabulary add Subagent "some asian"
```

> **Do NOT pin `paste_with_shift` manually.** The `hex-desktop` wrapper toggles `paste_with_shift` dynamically before every dictation/paste depending on whether the focused Niri window is a terminal (`Ctrl+Shift+V`) or a standard GUI app (`Ctrl+V`).

---

## 5. `hex-desktop` Wrapper & Niri Integration

On Wayland, Hex copies transcribed text and pastes via `wtype` using either `Ctrl+V` (`paste_with_shift=off`) or `Ctrl+Shift+V` (`paste_with_shift=on`). Terminals require `Ctrl+Shift+V`, whereas browsers and editors expect `Ctrl+V`.

This repository tracks `desktops/niri/bin/hex-desktop` and deploys it to `~/.local/bin/hex-desktop`:

- Queries `niri msg --json focused-window` (null-safe when no window is focused).
- Matches terminal `app_id`s: `{"kitty", "kdev", "ghostty", "com.mitchellh.ghostty"}`.
- Resolves `niri` and `hex` via `shutil.which` with `/usr/bin/...` fallback.
- Sets `hex settings set paste_with_shift on|off --json` only when needed, then runs `hex dictation toggle` or `hex paste-last`.

### Deploy Wrapper and Niri Overlay

```sh
./dotfiles.sh plan --module dictation --config-only
./dotfiles.sh apply --module dictation --config-only
```

Niri keybindings in `desktops/niri/overlays/dictation.kdl` (`repeat=false`):

- `F8` → `hex-desktop dictation toggle`
- `Ctrl+Alt+V` → `hex-desktop paste-last`

### Non-Systemd Distros (Void Linux) Session `PATH`

`dictation.kdl` invokes `hex-desktop` via `PATH` (no hardcoded home directory). On non-systemd distros such as **Void Linux**, ensure `$HOME/.local/bin` is exported in Niri's session `PATH` (for example in `~/.profile` or your session launch wrapper) before Niri starts, otherwise `spawn "hex-desktop"` will fail to resolve.

---

## Verify

```sh
# 1. Check Hex daemon, model, and CLI wrapper
hex status
hex model list
hex model status parakeet_unified_en
command -v hex-desktop wtype wl-copy

# 2. Check wrapper syntax and Niri config composition
python3 -m py_compile ~/.local/bin/hex-desktop
niri validate --config ~/.config/niri/config.kdl

# 3. Functional end-to-end test
# - Focus Kitty or Ghostty -> press F8, speak, press F8 -> verifies Ctrl+Shift+V paste.
# - Focus Firefox or VS Code -> press F8, speak, press F8 -> verifies Ctrl+V paste.
# - Press Ctrl+Alt+V -> verifies paste-last uses the right shortcut for the focused app.
```
