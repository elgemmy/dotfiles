#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP_BASE="$(mktemp -d)"
trap 'rm -rf -- "$TMP_BASE"' EXIT

pass() { printf 'PASS: %s\n' "$*"; }
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# 1. Bash syntax checks across all shell scripts
echo '=== 1. Bash syntax (bash -n) ==='
bash_files=()
while IFS= read -r -d '' f; do
  bash_files+=("$f")
done < <(find "$ROOT" -path "$ROOT/.git" -prune -o -type f -name '*.sh' -print0)

for extra in \
  "$ROOT/tools/restore-config-backup" \
  "$ROOT/installers/shared/appimages/bin/appimage-install" \
  "$ROOT/installers/shared/appimages/bin/appimage-update" \
  "$ROOT/installers/shared/appimages/bin/appimage-uninstall" \
  "$ROOT/installers/shared/tarapps/bin/tar-install" \
  "$ROOT/installers/shared/tarapps/bin/tar-update" \
  "$ROOT/installers/shared/tarapps/bin/tar-uninstall"; do
  [[ -f $extra ]] && bash_files+=("$extra")
done

for f in "${bash_files[@]}"; do
  bash -n "$f" || fail "bash -n failed on $f"
done
pass "bash -n checked ${#bash_files[@]} shell script(s)"

# 2. Optional shellcheck
echo '=== 2. ShellCheck (optional) ==='
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -x -e SC1091,SC2034,SC2317 \
    "$ROOT/dotfiles.sh" "$ROOT/install.sh" "$ROOT/lib/"*.sh \
    "$ROOT/tools/restore-config-backup" "$ROOT/tools/secret-scan.sh" \
    "$ROOT/tests/run.sh" "$ROOT/tests/container-smoke.sh" \
    || fail "shellcheck reported issues"
  pass "shellcheck clean"
else
  echo 'SKIP: shellcheck unavailable'
fi

# 3. Python syntax compilation
echo '=== 3. Python syntax (py_compile) ==='
py_files=()
while IFS= read -r -d '' f; do
  py_files+=("$f")
done < <(find "$ROOT" -path "$ROOT/.git" -prune -o -type f -name '*.py' -print0)
[[ -f $ROOT/desktops/niri/bin/hex-desktop ]] && py_files+=("$ROOT/desktops/niri/bin/hex-desktop")

mkdir -p "$TMP_BASE/pyc"
for f in "${py_files[@]}"; do
  python3 -c 'import py_compile, sys; py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)' \
    "$f" "$TMP_BASE/pyc/$(basename -- "$f").pyc" || fail "py_compile failed on $f"
done
pass "py_compile checked ${#py_files[@]} Python file(s)"

# 4. Secret scanner self-test + repo scan
echo '=== 4. Secret scanner ==='
scan_dir="$TMP_BASE/secret-selftest"
mkdir -p "$scan_dir/configs/noctalia" "$scan_dir/configs/editors/cursor"
# Construct synthetic triggers via concatenation so this test file itself stays clean
printf 'token=%s%s\n' 'ghp_' '1234567890abcdef1234567890' > "$scan_dir/leak1.txt"
printf '[location]\naddress = "Test City"\n' > "$scan_dir/configs/noctalia/bad.toml"
printf '{"%s%s": {"host": "linux"}}\n' 'remote.SSH.' 'remotePlatform' > "$scan_dir/configs/editors/cursor/settings.json"
printf 'path=%s%s/bin\n' '/ho' 'me/alice' > "$scan_dir/leak-home.conf"
: > "$scan_dir/secrets.env"
printf 'forbidden_token_xyz\n' > "$scan_dir/local-hit.txt"
printf 'forbidden_token_xyz\n' > "$TMP_BASE/local.regex"

scan_out="$TMP_BASE/selftest.out"
if "$ROOT/tools/secret-scan.sh" --root "$scan_dir" --local-regex "$TMP_BASE/local.regex" >"$scan_out" 2>&1; then
  fail "secret-scan unexpectedly passed on synthetic leaks"
fi
grep -Fq '[secret-pattern]' "$scan_out" || fail "secret-scan missed synthetic token"
grep -Fq '[noctalia-state-pii]' "$scan_out" || fail "secret-scan missed Noctalia [location]"
grep -Fq '[ssh-remote-platform]' "$scan_out" || fail "secret-scan missed remotePlatform"
grep -Fq '[hardcoded-home-path]' "$scan_out" || fail "secret-scan missed hardcoded home path"
grep -Fq '[forbidden-filename]' "$scan_out" || fail "secret-scan missed secrets.env"
grep -Fq '[local-deny-regex]' "$scan_out" || fail "secret-scan missed local deny regex"
pass "secret-scan self-test caught all 6 leak classes"

"$ROOT/tools/secret-scan.sh" --root "$ROOT" || fail "secret-scan failed on repository"
pass "secret-scan clean on repository"

# 5. Profile verification
echo '=== 5. Profiles ==='
(
  # shellcheck source=lib/common.sh
  source "$ROOT/lib/common.sh"
  for p in minimal developer desktop-niri desktop-gnome; do
    [[ -f $ROOT/profiles/$p ]] || fail "missing profile: $p"
    read_profile "$p"
    ((${#MODULES[@]} > 0)) || fail "empty profile: $p"
  done
)
pass "all 4 profiles parsed cleanly"

# 6. --plan zero-write test (must never write files or invoke sudo)
echo '=== 6. Plan zero-write test ==='
plan_tmp="$TMP_BASE/plan-home"
mkdir -p "$plan_tmp/home" "$plan_tmp/config" "$plan_tmp/data" "$plan_tmp/state"
before="$(find "$plan_tmp" -printf '%P\n' | sort)"
HOME="$plan_tmp/home" \
XDG_CONFIG_HOME="$plan_tmp/config" \
XDG_DATA_HOME="$plan_tmp/data" \
XDG_STATE_HOME="$plan_tmp/state" \
  "$ROOT/dotfiles.sh" plan --profile minimal --distro deb --non-interactive >/dev/null
HOME="$plan_tmp/home" \
XDG_CONFIG_HOME="$plan_tmp/config" \
XDG_DATA_HOME="$plan_tmp/data" \
XDG_STATE_HOME="$plan_tmp/state" \
  "$ROOT/dotfiles.sh" plan --profile minimal --distro deb --config-only --non-interactive >/dev/null
after="$(find "$plan_tmp" -printf '%P\n' | sort)"
[[ $before == "$after" ]] || fail "dotfiles.sh plan mutated filesystem"
pass "dotfiles.sh plan performed zero filesystem writes"

# 7. Codex Mixed-State Deploy / Idempotency / User-Edit Preservation / Undo Acceptance Test
echo '=== 7. Mixed-state deploy, idempotency, preservation & undo ==='
mix_tmp="$TMP_BASE/mixed"
export HOME="$mix_tmp/home"
export XDG_CONFIG_HOME="$mix_tmp/config"
export XDG_DATA_HOME="$mix_tmp/data"
export XDG_STATE_HOME="$mix_tmp/state"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME"

# (a) Existing drifted regular file
printf 'original-drifted-vimrc\n' > "$HOME/.vimrc"
# (b) Absent symlink target: $XDG_CONFIG_HOME/git/ignore
# (c) Absent seed target: $HOME/.gitconfig

"$ROOT/dotfiles.sh" apply --module vim --module git --config-only --distro deb --non-interactive >/dev/null

[[ -L $HOME/.vimrc ]] || fail "~/.vimrc should be symlinked"
[[ $(readlink -f -- "$HOME/.vimrc") == "$(readlink -f -- "$ROOT/configs/vim/vimrc")" ]] || fail "~/.vimrc target mismatch"
[[ -L $XDG_CONFIG_HOME/git/ignore ]] || fail "git/ignore should be symlinked"
[[ -f $HOME/.gitconfig && ! -L $HOME/.gitconfig ]] || fail "~/.gitconfig should be seeded as a regular file"

mapfile -t manifests < <(find "$XDG_STATE_HOME/dotfiles/deployments" -name manifest.tsv | sort)
((${#manifests[@]} == 1)) || fail "expected 1 deployment manifest, found ${#manifests[@]}"
deploy_dir="$(dirname -- "${manifests[0]}")"

# Verify strict idempotency: second apply creates zero new manifests
"$ROOT/dotfiles.sh" apply --module vim --module git --config-only --distro deb --non-interactive >/dev/null
mapfile -t manifests_after < <(find "$XDG_STATE_HOME/dotfiles/deployments" -name manifest.tsv | sort)
((${#manifests_after[@]} == 1)) || fail "idempotent re-apply created extra manifest"

# Simulate user editing the seeded ~/.gitconfig
printf '# post-deploy user edit\n' >> "$HOME/.gitconfig"

# Verify --dry-run restore changes nothing
"$ROOT/tools/restore-config-backup" --dry-run "$deploy_dir" >/dev/null
[[ -L $HOME/.vimrc ]] || fail "restore --dry-run unexpectedly removed ~/.vimrc symlink"
[[ -L $XDG_CONFIG_HOME/git/ignore ]] || fail "restore --dry-run unexpectedly removed git/ignore symlink"

# Perform actual restore
"$ROOT/tools/restore-config-backup" "$deploy_dir" >/dev/null

# Verify: original drifted file restored byte-for-byte, newly created symlink removed, user-edited seed preserved
[[ -f $HOME/.vimrc && ! -L $HOME/.vimrc ]] || fail "restored ~/.vimrc must be a regular file"
[[ $(<"$HOME/.vimrc") == 'original-drifted-vimrc' ]] || fail "restored ~/.vimrc content mismatch"
[[ ! -e $XDG_CONFIG_HOME/git/ignore && ! -L $XDG_CONFIG_HOME/git/ignore ]] || fail "fresh git/ignore symlink should have been removed"
[[ -f $HOME/.gitconfig ]] || fail "user-edited seeded ~/.gitconfig was deleted"
grep -Fq '# post-deploy user edit' "$HOME/.gitconfig" || fail "user edit in ~/.gitconfig was lost"
pass "mixed-state deploy, idempotency, user-edit preservation & undo"

# 7b. Conflict-free fresh deploy must STILL persist manifest.tsv
fresh_tmp="$TMP_BASE/fresh"
HOME="$fresh_tmp/home" XDG_CONFIG_HOME="$fresh_tmp/config" XDG_DATA_HOME="$fresh_tmp/data" XDG_STATE_HOME="$fresh_tmp/state" \
  bash -c 'mkdir -p "$HOME" && "$1/dotfiles.sh" apply --module vim --config-only --distro deb --non-interactive >/dev/null' _ "$ROOT"
fresh_manifests="$(find "$fresh_tmp/state/dotfiles/deployments" -name manifest.tsv | wc -l)"
((fresh_manifests == 1)) || fail "conflict-free fresh deploy failed to persist manifest.tsv"

# 7c. Post-deploy atomic replacement of symlink is detected by check AND preserved by restore
echo '=== 8. Atomic-rename detection & post-deploy preservation ==='
HOME="$fresh_tmp/home" XDG_CONFIG_HOME="$fresh_tmp/config" XDG_DATA_HOME="$fresh_tmp/data" XDG_STATE_HOME="$fresh_tmp/state" \
  "$ROOT/dotfiles.sh" check --module vim --distro deb >/dev/null || fail "dotfiles.sh check failed on healthy symlink"

rm -f "$fresh_tmp/home/.vimrc"
printf 'atomic-writer-replacement\n' > "$fresh_tmp/home/.vimrc"
check_out="$TMP_BASE/check-atomic.out"
if HOME="$fresh_tmp/home" XDG_CONFIG_HOME="$fresh_tmp/config" XDG_DATA_HOME="$fresh_tmp/data" XDG_STATE_HOME="$fresh_tmp/state" \
  "$ROOT/dotfiles.sh" check --module vim --distro deb >"$check_out" 2>&1; then
  fail "dotfiles.sh check failed to detect symlink replaced by regular file"
fi
grep -Fq '[replaced-by-file]' "$check_out" || fail "check output did not report [replaced-by-file]"

fresh_deploy_dir="$(dirname -- "$(find "$fresh_tmp/state/dotfiles/deployments" -name manifest.tsv | head -n 1)")"
"$ROOT/tools/restore-config-backup" "$fresh_deploy_dir" >/dev/null 2>&1
[[ -f $fresh_tmp/home/.vimrc && ! -L $fresh_tmp/home/.vimrc ]] || fail "restore clobbered post-deploy regular file"
[[ $(<"$fresh_tmp/home/.vimrc") == 'atomic-writer-replacement' ]] || fail "restore altered post-deploy regular file"
pass "atomic-rename detection and post-deploy regular file preservation"

# 7d. Mid-deployment rollback
echo '=== 9. Mid-deployment rollback ==='
rb_tmp="$TMP_BASE/rollback"
mkdir -p "$rb_tmp/home" "$rb_tmp/config" "$rb_tmp/data" "$rb_tmp/state"
printf 'keep-me\n' > "$rb_tmp/home/.vimrc"
if (
  export HOME="$rb_tmp/home" XDG_CONFIG_HOME="$rb_tmp/config" XDG_DATA_HOME="$rb_tmp/data" XDG_STATE_HOME="$rb_tmp/state"
  # shellcheck source=lib/common.sh
  source "$ROOT/lib/common.sh"
  # shellcheck source=lib/deploy.sh
  source "$ROOT/lib/deploy.sh"
  deploy_entries_for_modules deb vim git | DEPLOY_FAIL_AFTER=2 deploy_apply >/dev/null 2>&1
); then
  fail "DEPLOY_FAIL_AFTER=2 unexpectedly succeeded"
fi
[[ -f $rb_tmp/home/.vimrc && ! -L $rb_tmp/home/.vimrc ]] || fail "rollback did not restore regular ~/.vimrc"
[[ $(<"$rb_tmp/home/.vimrc") == 'keep-me' ]] || fail "rollback corrupted ~/.vimrc"
[[ ! -e $rb_tmp/config/git/ignore && ! -L $rb_tmp/config/git/ignore ]] || fail "rollback left behind git/ignore"
pass "mid-deployment transactional rollback"

# A parser failure must reject the entire batch, even after a valid row.
preflight_tmp="$TMP_BASE/manifest-preflight"
mkdir -p "$preflight_tmp/home"
printf 'vim\tsymlink\tconfigs/vim/vimrc\t$HOME/.vimrc\t*\nmalformed\n' > "$preflight_tmp/manifest.tsv"
if HOME="$preflight_tmp/home" XDG_CONFIG_HOME="$preflight_tmp/config" \
  XDG_STATE_HOME="$preflight_tmp/state" MANIFEST_FILE="$preflight_tmp/manifest.tsv" \
  "$ROOT/dotfiles.sh" apply --module vim --distro deb --config-only >/dev/null 2>&1; then
  fail "apply accepted a malformed manifest"
fi
[[ ! -L $preflight_tmp/home/.vimrc && ! -e $preflight_tmp/state ]] || \
  fail "apply changed files before validating the whole manifest"
pass "malformed deployment manifest changed no files"

# A broken parent discovered before mutation leaves every backup retryable.
restore_tmp="$TMP_BASE/restore-preflight"
mkdir -p "$restore_tmp/home/first" "$restore_tmp/home/second"
printf 'original first\n' > "$restore_tmp/home/first/config"
printf 'original second\n' > "$restore_tmp/home/second/config"
printf 'vim\tsymlink\tconfigs/vim/vimrc\t$HOME/first/config\t*\nvim\tsymlink\tconfigs/vim/vimrc\t$HOME/second/config\t*\n' \
  > "$restore_tmp/manifest.tsv"
HOME="$restore_tmp/home" XDG_CONFIG_HOME="$restore_tmp/config" \
  XDG_STATE_HOME="$restore_tmp/state" MANIFEST_FILE="$restore_tmp/manifest.tsv" \
  "$ROOT/dotfiles.sh" apply --module vim --distro deb --config-only >/dev/null
restore_deployment="$(<"$restore_tmp/state/dotfiles/last-deployment")"
rm -- "$restore_tmp/home/first/config"
rmdir -- "$restore_tmp/home/first"
touch "$restore_tmp/home/first"
if "$ROOT/tools/restore-config-backup" --dry-run "$restore_deployment" >/dev/null 2>&1 ||
   "$ROOT/tools/restore-config-backup" "$restore_deployment" >/dev/null 2>&1; then
  fail "restore accepted a non-directory destination parent"
fi
[[ -L $restore_tmp/home/second/config ]] || fail "restore modified a target before preflight"
rm -- "$restore_tmp/home/first"
"$ROOT/tools/restore-config-backup" "$restore_deployment" >/dev/null
"$ROOT/tools/restore-config-backup" "$restore_deployment" >/dev/null 2>&1
[[ $(<"$restore_tmp/home/first/config") == 'original first' &&
   $(<"$restore_tmp/home/second/config") == 'original second' ]] || fail "restore retry lost a backup"
pass "restore preflight and retry preserved both original files"

# 10. kdev.desktop check (dev.kitty-session, no daily.kitty-session, no hardcoded /home)
echo '=== 10. kdev.desktop check ==='
kdev="$ROOT/configs/kitty/desktop/kdev.desktop"
[[ -f $kdev ]] || fail "missing $kdev"
grep -Fq 'dev.kitty-session' "$kdev" || fail "kdev.desktop must reference dev.kitty-session"
! grep -Fq 'daily.kitty-session' "$kdev" || fail "kdev.desktop still references legacy daily.kitty-session"
pass "kdev.desktop references dev.kitty-session cleanly"

# 11. Noctalia validation + Python tool unit tests (noctalia-status, noctalia-prune-state, editor-diff)
echo '=== 11. Noctalia & Python tools ==='
if [[ -f $ROOT/configs/noctalia/10-dotfiles.toml ]] && command -v noctalia >/dev/null 2>&1; then
  noc_out="$TMP_BASE/noctalia-validate.out"
  noctalia config validate "$ROOT/configs/noctalia/10-dotfiles.toml" >"$noc_out" 2>&1 \
    || { cat "$noc_out" >&2; fail "noctalia config validate failed"; }
  if grep -Eiq '\bwarn(ing)?\b' "$noc_out"; then
    cat "$noc_out" >&2
    fail "noctalia config validate emitted warnings"
  fi
  pass "noctalia config validate passed with 0 warnings"
else
  echo 'SKIP: noctalia binary or 10-dotfiles.toml unavailable'
fi

# Unit test noctalia-status.py & noctalia-prune-state.py on synthetic TOML
noc_tmp="$TMP_BASE/noctalia-unit"
mkdir -p "$noc_tmp/cfg" "$noc_tmp/state"
cat > "$noc_tmp/cfg/10-dotfiles.toml" <<'EOF'
config_version = 20

[theme]
name = "Gruvbox"
mode = "dark"

[bar.default]
thickness = 34
EOF
cat > "$noc_tmp/state/settings.toml" <<'EOF'
config_version = 20

[theme]
name = "Gruvbox"
mode = "light"

[location]
address = "Synthetic City"
EOF

status_json="$(python3 "$ROOT/tools/noctalia-status.py" --config-dir "$noc_tmp/cfg" --state-file "$noc_tmp/state/settings.toml" --json)"
python3 - "$status_json" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["counts"]["active"] == 1, d
assert d["counts"]["redundant-equal"] == 2, d
assert d["counts"]["overridden-by-state"] == 1, d
PY

python3 "$ROOT/tools/noctalia-prune-state.py" --config-dir "$noc_tmp/cfg" --state-file "$noc_tmp/state/settings.toml" --dry-run >/dev/null
python3 "$ROOT/tools/noctalia-prune-state.py" --config-dir "$noc_tmp/cfg" --state-file "$noc_tmp/state/settings.toml" --apply --force >/dev/null
ls "$noc_tmp/state"/settings.toml.bak.* >/dev/null 2>&1 || fail "noctalia-prune-state did not create backup"
python3 - "$noc_tmp/state/settings.toml" <<'PY'
import sys, tomllib
with open(sys.argv[1], "rb") as fh:
    data = tomllib.load(fh)
assert "config_version" not in data, data
assert "name" not in data.get("theme", {}), data
assert data["theme"]["mode"] == "light", data
assert data["location"]["address"] == "Synthetic City", data
PY
pass "noctalia-status.py & noctalia-prune-state.py unit tests"

# Unit test editor-diff.py on synthetic JSONC
ed_tmp="$TMP_BASE/editor-unit"
mkdir -p "$ed_tmp/repo/configs/editors/vscode" "$ed_tmp/cfg/Code/User"
cat > "$ed_tmp/repo/configs/editors/vscode/settings.seed.json" <<'EOF'
{
  // Seed baseline
  "editor.fontSize": 14,
  "workbench.colorTheme": "Void Helm",
  "custom.url": "https://example.com/a//b",
}
EOF
cat > "$ed_tmp/cfg/Code/User/settings.json" <<'EOF'
{
  /* Live editor file with comments and trailing commas */
  "editor.fontSize": 14,
  "workbench.colorTheme": "Other Theme",
  "liveOnly.noise": true,
}
EOF
ed_json="$(python3 "$ROOT/tools/editor-diff.py" --editor vscode --repo-root "$ed_tmp/repo" --config-home "$ed_tmp/cfg" --json)"
python3 - "$ed_json" <<'PY'
import json, sys
d = json.loads(sys.argv[1])["vscode"]
assert d["counts"] == {"MATCH": 1, "DIFF": 1, "MISSING_IN_LIVE": 1}, d
PY
pass "editor-diff.py JSONC parsing & curated-key diff"

# 12. Isolated niri validate
echo '=== 12. Isolated niri validate ==='
if [[ -f $ROOT/desktops/niri/config.seed.kdl ]] && command -v niri >/dev/null 2>&1; then
  niri_tmp="$TMP_BASE/niri-home"
  mkdir -p "$niri_tmp/home" "$niri_tmp/config" "$niri_tmp/data" "$niri_tmp/state"
  HOME="$niri_tmp/home" XDG_CONFIG_HOME="$niri_tmp/config" XDG_DATA_HOME="$niri_tmp/data" XDG_STATE_HOME="$niri_tmp/state" \
    "$ROOT/dotfiles.sh" apply --module niri --module dictation --config-only --distro deb --non-interactive >/dev/null
  niri validate --config "$niri_tmp/config/niri/config.kdl" || fail "niri validate failed"
  [[ -x $niri_tmp/data/hex-english/translate && -s $niri_tmp/data/hex-english/model ]] || fail "missing Hex English defaults"
  python3 - "$niri_tmp/home/.local/bin/hex-desktop" <<'PYTEST'
import runpy, sys
from unittest.mock import patch
wrapper = runpy.run_path(sys.argv[1])
for app in ("kitty", "kdev", "herdr-app", "com.mitchellh.ghostty"):
    assert wrapper["terminal"]({"app_id": app})
for app in ("Chatgpt", "google-chrome", None):
    assert not wrapper["terminal"]({"app_id": app})
with patch("subprocess.run") as call, patch("shutil.which", return_value=None):
    call.return_value.returncode = 0
    call.return_value.stdout = b"text/plain\nx-kde-passwordManagerHint\n"
    assert wrapper["paste"]("example", False, None, lambda: True) == 1
    call.assert_called_once_with(["wl-paste", "--list-types"], capture_output=True, timeout=3)
PYTEST
  pass "isolated niri validate passed"
else
  echo 'SKIP: niri binary or desktops/niri/config.seed.kdl unavailable'
fi

# 13. Distro detection & adapter unit tests
echo '=== 13. Distro detection & adapters ==='
(
  # shellcheck source=lib/common.sh
  source "$ROOT/lib/common.sh"
  # shellcheck source=lib/pkg.sh
  source "$ROOT/lib/pkg.sh"

  os_tmp="$TMP_BASE/os-releases"
  mkdir -p "$os_tmp"
  printf 'ID=ubuntu\nID_LIKE=debian\n' > "$os_tmp/ubuntu"
  printf 'ID=debian\n' > "$os_tmp/debian"
  printf 'ID="void"\n' > "$os_tmp/void"
  printf 'ID=arch\n' > "$os_tmp/arch"
  printf 'ID=cachyos\nID_LIKE=arch\n' > "$os_tmp/cachyos"
  printf 'ID=fedora\n' > "$os_tmp/fedora"
  printf 'ID=unknownos\n' > "$os_tmp/unknown"

  [[ $(detect_distro "$os_tmp/ubuntu") == deb ]] || fail "detect ubuntu failed"
  [[ $(detect_distro "$os_tmp/debian") == deb ]] || fail "detect debian failed"
  [[ $(detect_distro "$os_tmp/void") == void ]] || fail "detect void failed"
  [[ $(detect_distro "$os_tmp/arch") == arch ]] || fail "detect arch failed"
  [[ $(detect_distro "$os_tmp/cachyos") == arch ]] || fail "detect arch derivative failed"
  [[ $(detect_distro "$os_tmp/fedora") == fedora ]] || fail "detect fedora failed"
  if (detect_distro "$os_tmp/unknown") >/dev/null 2>&1; then
    fail "detect_distro should reject unknown OS"
  fi

  for d in deb void arch fedora; do
    pkg_load_adapter "$d"
    mapfile -t pkgs < <(pkg_collect_modules "$d" core zsh git vim)
    ((${#pkgs[@]} > 0)) || fail "no packages collected for $d minimal modules"
    # Verify deduplication (calling with duplicate module names yields identical count)
    mapfile -t pkgs_dup < <(pkg_collect_modules "$d" core core zsh git vim vim)
    ((${#pkgs[@]} == ${#pkgs_dup[@]})) || fail "pkg_collect_modules failed to deduplicate for $d"
  done
)
pass "distro detection and all 4 distro package adapters"

echo '=== 14. Zsh utility smoke test ==='
if command -v zsh >/dev/null 2>&1; then
  zsh_tmp="$TMP_BASE/zsh-utils"
  mkdir -p "$zsh_tmp/home/bin" "$zsh_tmp/work/case dir"
  printf 'needle\n' > "$zsh_tmp/work/case dir/case.txt"
  printf 'needle\n' > "$zsh_tmp/work/decoy.log"
  for tool in rg fd; do
    printf '#!/bin/sh\nexit 93\n' > "$zsh_tmp/home/bin/$tool"
  done
  printf '#!/bin/sh\ngrep -m1 case\n' > "$zsh_tmp/home/bin/fzf"
  printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$zsh_tmp/home/bin/vim"
  chmod +x "$zsh_tmp/home/bin/"*
  zsh -n "$ROOT/configs/zsh/zshrc" || fail "invalid zsh loader"
  zsh -n "$ROOT/configs/zsh/modules/main.zsh" || fail "invalid zsh module"
  env -i HOME="$zsh_tmp/home" PATH="$(getconf PATH)" TERM=xterm \
    "$(command -v zsh)" -fic '
      source "$1"
      [[ "$aliases[grep]" == rg && "$aliases[find]" == fd ]] || exit 1
      cd "$2" || exit 1
      [[ "$(grepf needle "*.txt")" == "./case dir/case.txt:needle" ]] || exit 1
      (fcd "case dir" && [[ "$PWD" == "$2/case dir" ]]) || exit 1
      [[ "$(vff)" == $'"'"'--\n./case dir/case.txt'"'"' ]] || exit 1
    ' zsh "$ROOT/configs/zsh/modules/main.zsh" "$zsh_tmp/work" || fail "Zsh search helpers"
  pass "Zsh search helpers work with rg and fd aliases enabled"
else
  echo 'SKIP: zsh unavailable'
fi

echo 'ALL OFFLINE TESTS PASSED'
