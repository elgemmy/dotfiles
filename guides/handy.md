# Handy Voice Dictation Guide (`0.9.8`)

Offline, local speech-to-text dictation on Linux/Wayland using **Handy** (`0.9.8`) with Niri keybindings and `ydotool` paste synthesis.

> **Security:** Handy stores mutable runtime state in `~/.local/share/com.pais.handy/settings_store.json`. **Never** symlink this file into Git and **never** commit AI post-processing API keys or `history.db` / `recordings/`.

---

## 1. Prerequisites

Install Wayland clipboard and input synthesis packages:

```sh
# Debian / Ubuntu
sudo apt-get install -y wl-clipboard ydotool
# Or via the repo installer:
./installers/install-software.sh handy
```

On Arch, Void, or Fedora, install `wl-clipboard` and `ydotool` with the native package manager (`pacman`, `xbps-install`, or `dnf`).

### Enable `ydotoold` and `/dev/uinput` Access

Handy relies on `ydotool` to synthesize `Ctrl+V` on Wayland. Your user must belong to the `input` group so `/dev/uinput` is writable:

```sh
sudo usermod -aG input "$USER"
# Log out and log back in for the new group membership to take effect.

# On systemd distros (Debian/Ubuntu, Arch, Fedora):
systemctl --user enable --now ydotool.service
```

On non-systemd distros (such as Void Linux), run `ydotoold` via a user supervisor or session startup helper.

---

## 2. Install Handy

- **Debian / Ubuntu:** Download the upstream Handy `.deb` (`0.9.8` or newer) and install locally:
  ```sh
  sudo apt-get install -y ./handy_*.deb
  ```
  Installs `/usr/bin/handy`, `/usr/lib/Handy/`, and the bundled Silero VAD model at `/usr/lib/Handy/resources/models/silero_vad_v4.onnx`.
- **Arch / Void / Fedora:** Install from the upstream AppImage (via `appimage-install`) or distro/AUR package so `handy` is available on `PATH`.

### Autostart

Keep Handy running persistently in the background (`start_hidden: true`, `show_tray_icon: true`) via XDG autostart at `~/.config/autostart/Handy.desktop`:

```ini
[Desktop Entry]
Type=Application
Name=Handy
Exec=/usr/bin/handy
X-GNOME-Autostart-enabled=true
```

---

## 3. Shared HuggingFace Model Cache

Handy downloads GGUF models into the local HuggingFace cache (`~/.cache/huggingface/hub/models--handy-computer--*`). **Never commit model weights to Git.**

| Model | Size | Notes |
| --- | --- | --- |
| `handy-computer/parakeet-unified-en-0.6b-gguf/parakeet-unified-en-0.6b-Q8_0.gguf` | ~698 MB | Fast primary English model — **shared with Hex** (zero duplicate download) |
| `cohere-transcribe-arabic-07-2026-Q5_K_M.gguf` | ~1.7 GB | Optional multilingual / Arabic model |
| `whisper-large-v3-Q5_K_M.gguf` | ~1.1 GB | Optional Whisper Large v3 fallback |

Download the desired model(s) from Handy's Settings UI; Hex automatically discovers the shared Parakeet model from the HuggingFace cache.

---

## 4. Portable Configuration Reference

Handy writes its settings to `~/.local/share/com.pais.handy/settings_store.json`. Configure these portable keys in Handy's UI (or inspect them in `settings_store.json` while Handy is closed):

| Key | Recommended Value | Purpose |
| --- | --- | --- |
| `selected_model` | `handy-computer/parakeet-unified-en-0.6b-gguf/parakeet-unified-en-0.6b-Q8_0.gguf` | Fast local transcription (shared with Hex) |
| `selected_language` | `"ar"` (or `"en"` / `"auto"`) | Input language preference |
| `translate_to_english` | `true` | Translate non-English speech to English when supported |
| `vad_enabled` | `true` | Silero VAD silence trimming |
| `filler_word_removal_enabled` | `true` | Strip filler words automatically |
| `model_unload_timeout` | `"min5"` | Release RAM/VRAM after 5 minutes idle |
| `audio_feedback` / theme | `true` / `"marimba"` | Audible start/stop chime |
| `overlay_position` | `"bottom"` | Bottom recording pill |
| `overlay_style` | `"live"` | Live waveform/status pill |
| `paste_method` | `"ctrl_v"` | Paste via `Ctrl+V` |
| `clipboard_handling` | `"copy_to_clipboard"` | Copy transcript with `wl-copy` before paste |
| `paste_delay_ms` / `paste_delay_after_ms` | `60` / `60` | Reliable Wayland paste timing |
| `typing_tool` | `"auto"` (with `ydotool` installed) | Wayland keystroke synthesizer |
| `start_hidden` / `show_tray_icon` | `true` / `true` | Background daemon mode |

> **AI Post-Processing Warning:** If you enable AI post-processing (e.g., OpenRouter), enter your API key only inside the local Handy app. Never export or commit `settings_store.json` with API keys populated.

---

## 5. Niri Integration (`desktops/niri/overlays/dictation.kdl`)

Wayland apps cannot bind global shortcuts directly, so Niri owns the hotkeys and invokes Handy's CLI IPC via `PATH`.

Deploy the dictation overlay:

```sh
./dotfiles.sh plan --module dictation --config-only
./dotfiles.sh apply --module dictation --config-only
```

What `desktops/niri/overlays/dictation.kdl` configures:

- **Floating bottom pill `window-rule`**: matches `app-id="^Handy$" title="^Recording$"` with `open-floating true`, `open-focused false`, `default-floating-position x=0 y=30 relative-to="bottom"`, and focus-ring/border/shadow disabled so recording never steals focus.
- **Keybindings (`repeat=false`)**:
  - `Ctrl+Space` → `handy --toggle-transcription`
  - `Ctrl+Shift+Space` → `handy --toggle-post-process`
  - `Ctrl+Alt+Escape` → `handy --cancel`

---

## 6. End-to-End Flow

1. Focus any input field (browser, editor, or terminal) and tap `Ctrl+Space`.
2. Niri runs `handy --toggle-transcription`; the bottom recording pill appears without stealing focus and plays the marimba chime.
3. Speak, then tap `Ctrl+Space` again (or `Ctrl+Alt+Escape` to cancel).
4. Handy transcribes locally, copies the text via `wl-copy`, and synthesizes `Ctrl+V` via `ydotool`.

---

## Verify

```sh
# 1. Confirm prerequisites and permissions
command -v handy wl-copy ydotool
groups | grep -qw input && echo "input group OK"
ls -l /dev/uinput
systemctl --user is-active ydotool.service

# 2. Confirm Handy process and Niri config are valid
pgrep -x handy
niri validate --config ~/.config/niri/config.kdl

# 3. Functional test
# Focus a GUI text editor, tap Ctrl+Space, speak a short phrase, tap Ctrl+Space again,
# and verify the transcript pastes cleanly. Repeat in a terminal if using Ctrl+Shift+V via Hex.
```
