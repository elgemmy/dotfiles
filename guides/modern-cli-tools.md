# Modern CLI Tools Guide

Enhanced command-line tools that improve upon traditional Unix utilities with better performance, ergonomics, and output.

---

## Core Modern Replacements

### `bat` — Better `cat`
Modern `cat` with syntax highlighting and Git integration.

```bash
bat file.py                    # Syntax highlighting
bat file.py --style=numbers    # Show line numbers
bat *.py                       # Multiple files with headers
bat file.py | head -20         # Plain output in pipes
```

### `fd` — Better `find`
Simple, fast alternative to `find` that respects `.gitignore` by default.

```bash
fd .py                         # Find .py files
fd config                      # Find files/dirs matching "config"
fd -e py                       # Find by extension
fd -t f config                 # Files only (-t d for directories)
fd config /etc                 # Search inside a specific directory
```

### `ripgrep` (`rg`) — Better `grep`
Fast recursive text search that skips binary and ignored files automatically.

```bash
rg "function"                  # Search current directory
rg "function" --type py        # Python files only
rg "function" -A 3 -B 3        # 3 lines context before/after
rg "function" -g "*.py"        # Glob filter
rg "function" --stats          # Show search statistics
```

### `eza` — Better `ls`
Modern `ls` with Git status, tree view, and clear formatting.

```bash
eza -la                        # Long format with hidden files
eza --tree --level=2           # Tree view with depth limit
eza --long --header --git      # Include Git status
```

---

## System, Network & Data Tools

### `htop` — Better `top`
```bash
htop                           # Interactive process viewer
htop -u "$USER"                # Filter to current user
```

### `tree` — Directory Structure
```bash
tree -L 2                      # Limit depth to 2 levels
tree -I "node_modules|.git"    # Ignore noisy directories
```

### `httpie` (`http`) — Human-Friendly HTTP Client
```bash
http GET https://api.example.com/users
http POST https://api.example.com/users name="Alex" active:=true
```

### `jq` — JSON Processor
```bash
curl -s https://api.github.com/users/octocat | jq '{name, location}'
jq empty data.json && echo "Valid JSON"
```

### `sqlite3` — Lightweight Database CLI
```bash
sqlite3 myapp.db ".tables"
sqlite3 myapp.db "SELECT * FROM users LIMIT 5;"
```

### `nmap` — Network Discovery
Only use `nmap` on networks you own or have explicit permission to scan.
```bash
nmap -sn 192.168.1.0/24        # Host discovery on local LAN
```

---

## Debian / Ubuntu Command Name Compatibility

Debian and Ubuntu package `fd` as `fd-find` (`fdfind`) and `bat` as `batcat`.
This repository's Debian adapter (`installers/deb/_adapter.sh`) automatically creates compatibility symlinks in `~/.local/bin/{bat,fd}` so scripts and muscle memory work identically across Debian/Ubuntu, Arch, Void, and Fedora.

If you prefer shell aliases on a minimal machine, add them to your untracked `~/.zshrc.local`:

```bash
# ~/.zshrc.local
alias ll='eza -la --git'
alias tree2='tree -L 2'
alias json='jq .'
```

---

## Practical Combinations

```bash
# Find Python files containing TODO
fd -e py -x rg "TODO" {}

# Validate all JSON files under current directory
fd -e json -x sh -c 'jq empty "$1" && echo "OK: $1" || echo "INVALID: $1"' _ {}

# Check git status across immediate subdirectories
fd -t d -H '^\.git$' --max-depth 2 -x sh -c 'repo="${1%/.git}"; echo "=== $repo ==="; git -C "$repo" status -s' _ {}
```

---

## When to Stick with Traditional Tools

Use POSIX `cat`, `find`, `grep`, and `ls` inside portable shell scripts and CI pipelines where predictable output and minimal dependencies matter.

---

## Verify

```bash
for tool in bat fd rg eza htop tree jq; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf 'OK  %-6s -> %s\n' "$tool" "$(command -v "$tool")"
  else
    printf 'MISS %-5s\n' "$tool"
  fi
done
```
