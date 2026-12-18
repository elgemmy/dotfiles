# Hex Voice Dictation Guide (`3.9.0`)

Local, observable voice dictation on Linux/Wayland using **Hex** (`3.9.0`), scriptable CLI configuration, shared Parakeet GGUF weights, and the tracked `hex-desktop` terminal-aware Niri wrapper.

> **Note:** Hex stores mutable app state in `~/.local/share/hex/settings.json` and `history.json`. **Never** symlink `settings.json` into Git — configure Hex reproducibly via the `hex` CLI commands below.

---

## 1. Prerequisites

Install Wayland paste and Vulkan packages:

```sh
# Debian / Ubuntu
sudo apt-get install -y wtype wl-clipboard ydotool libsecret-tools libnotify-bin xdg-utils mesa-vulkan-drivers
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

## 5. Niri shortcuts

```sh
./dotfiles.sh plan --module dictation --config-only
./dotfiles.sh apply --module dictation --config-only --non-interactive
```

| Shortcut | Action |
| --- | --- |
| F8 | Start or finish local dictation |
| Ctrl+Space | Start or finish English dictation via the selected cloud provider |
| Ctrl+Alt+V | Paste the last ordinary dictation |

The finishing shortcut chooses the output. Keep the same field focused. Hex handles ordinary paste. For English, `hex-desktop` sends only the transcript to the provider, then pastes one UTF-8 line using `ydotool`. Both paths use Ctrl+Shift+V in Kitty, KDev, Ghostty and Herdr, and Ctrl+V elsewhere. Paste Last skips printed transcripts.

### Optional English setup

Deployment seeds missing translator and model files. The default is OpenAI Sol. With Cargo and a desktop keyring installed, run once as the desktop user. The pinned `wl-copy` supports `--sensitive` and stays outside PATH.

```sh
english_dir="${XDG_DATA_HOME:-$HOME/.local/share}/hex-english"
cargo install --locked --version '=0.9.5' --bin wl-copy --root "$english_dir" wl-clipboard-rs-tools
# A running ydotoold needs access to /dev/uinput for this user.
test -w /dev/uinput && systemctl --user enable --now ydotool.service
systemctl --user is-active ydotool.service
# Only on first setup, enter the key at the hidden prompt.
secret-tool store --label="Hex English" application hex-english provider openai
"$english_dir/translate" --check
```

The daemon needs write access to `/dev/uinput`. On non-systemd hosts, run `ydotoold` under a session supervisor. Ensure `~/.local/bin` is on Niri’s PATH.

The wrapper skips protected or unsupported clipboard contents. It restores one format, such as PNG or plain text, unless ownership changes. Rich formatting can be lost. Clipboard managers may ignore the sensitive-content hint.

## Verify

```sh
# 1. Check Hex daemon, model, and CLI wrapper
hex status
hex model list
hex model status parakeet_unified_en
command -v hex-desktop wtype wl-copy wl-paste ydotool secret-tool

# 2. Check wrapper syntax and Niri config composition
python3 -m py_compile ~/.local/bin/hex-desktop
niri validate --config ~/.config/niri/config.kdl

# 3. Functional end-to-end test
# - Focus Kitty or Ghostty -> press F8, speak, press F8 -> verifies Ctrl+Shift+V paste.
# - Focus Firefox or VS Code -> press F8, speak, press F8 -> verifies Ctrl+V paste.
# - Try Ctrl+Space twice with synthetic speech in an editor, Codex and a terminal.
#   Check punctuation, focus, clipboard restoration and that nothing is submitted.
# - Press Ctrl+Alt+V -> verifies paste-last uses the right shortcut for the focused app.
```
