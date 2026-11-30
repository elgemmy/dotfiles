#!/usr/bin/env bash
set -Eeuo pipefail

# Public-repo security & PII gate.
# Scans tracked and untracked candidate files (excluding .git/ and self) for:
#   - Generic secret/token patterns
#   - Forbidden filenames (secrets.env, .env, *.pem, *.key, credentials.json, etc.)
#   - Noctalia machine-state/location sections ([location], address =, [lockscreen_widgets], [wallpaper.*])
#   - Editor SSH host mappings (remote.SSH.remotePlatform)
#   - Hardcoded /home/<username> paths
#   - Optional untracked local regex deny-list (~/.config/dotfiles/secret-scan.local.regex
#     or $DOTFILES_SECRET_SCAN_LOCAL_REGEX)
#
# IMPORTANT: Keep this public script strictly free of personal city or employer literals.

SCRIPT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
SCAN_ROOT="$SCRIPT_ROOT"
LOCAL_REGEX_FILE="${DOTFILES_SECRET_SCAN_LOCAL_REGEX:-${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles/secret-scan.local.regex}"

usage() {
  cat <<'EOF'
Usage: secret-scan.sh [--root <dir>] [--local-regex <file>]

Scans repository candidate files for secrets, forbidden filenames, hardcoded
home paths, Noctalia location/machine state, editor SSH host maps, and optional
local deny-list regexes. Exits 0 if clean, 1 if findings are detected.
EOF
}

while (($#)); do
  case "$1" in
    --root)
      (($# >= 2)) || { echo "ERROR: --root requires a directory" >&2; exit 2; }
      SCAN_ROOT="$(cd -- "$2" && pwd -P)"
      shift 2
      ;;
    --local-regex)
      (($# >= 2)) || { echo "ERROR: --local-regex requires a file" >&2; exit 2; }
      LOCAL_REGEX_FILE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

findings=0

report_finding() {
  local rule=$1 rel=$2 detail=$3
  printf 'SECRET-SCAN FAIL [%s] %s: %s\n' "$rule" "$rel" "$detail" >&2
  findings=$((findings + 1))
}

collect_files() {
  if [[ -e $SCAN_ROOT/.git ]] && command -v git >/dev/null 2>&1; then
    git -C "$SCAN_ROOT" ls-files -z --cached --others --exclude-standard
  else
    (
      cd -- "$SCAN_ROOT"
      find . \( -path './.git' -o -path '*/__pycache__' \) -prune -o -type f -print0 | sed -z 's|^\./||'
    )
  fi
}

# Load optional untracked local regex patterns (one extended regex per line).
declare -a local_patterns=()
if [[ -n $LOCAL_REGEX_FILE && -r $LOCAL_REGEX_FILE ]]; then
  while IFS= read -r pat || [[ -n $pat ]]; do
    [[ -z $pat || $pat == \#* ]] && continue
    if grep -Ei -- "$pat" /dev/null >/dev/null 2>&1; then
      :
    elif (($? != 1)); then
      printf 'ERROR: invalid local deny-list expression in %s\n' "$LOCAL_REGEX_FILE" >&2
      exit 2
    fi
    local_patterns+=("$pat")
  done < "$LOCAL_REGEX_FILE"
fi

SECRET_REGEX='BEGIN ([A-Z0-9 ]+ )?PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{20,}|xox[baprs]-[0-9A-Za-z-]{10,}|Bearer [A-Za-z0-9._-]{20,}'
API_KEY_REGEX='api_key[[:space:]]*[:=][[:space:]]*["'\''][^"'\'']{8,}["'\'']'
NOCTALIA_PII_REGEX='^\[location\]|^[[:space:]]*address[[:space:]]*=|^\[lockscreen_widgets\]|^\[wallpaper\.'
SSH_PLATFORM_REGEX='remote\.SSH\.remotePlatform'
HOME_PATH_LINE_REGEX='(^|[^A-Za-z0-9_}$])/home/[a-zA-Z0-9_][a-zA-Z0-9._-]*'
HOME_PATH_TOKEN_REGEX='/home/[a-zA-Z0-9_][a-zA-Z0-9._-]*'
SAFE_HOME_ALLOW='^/home/(user|username|youruser|example)$'

scanned=0
file_list="$(mktemp)"
trap 'rm -f -- "$file_list"' EXIT
if ! collect_files > "$file_list"; then
  printf 'ERROR: cannot enumerate scan candidates in %s\n' "$SCAN_ROOT" >&2
  exit 2
fi
while IFS= read -r -d '' rel; do
  [[ -n $rel ]] || continue
  abs="$SCAN_ROOT/$rel"
  [[ -f $abs || -L $abs ]] || continue

  # Self-exclude this scanner from content matching.
  if [[ $rel == 'tools/secret-scan.sh' ]]; then
    continue
  fi

  scanned=$((scanned + 1))
  base="${rel##*/}"

  # 1. Forbidden filenames
  case "$base" in
    secrets.env|.zshrc.work|.env|credentials.json|notification_history.enc|*.pem|*.key|*.un~|*.swp|*.swo)
      report_finding 'forbidden-filename' "$rel" "disallowed filename '$base'"
      ;;
    .env.*)
      case "$base" in
        .env.example|.env.template) ;;
        *) report_finding 'forbidden-filename' "$rel" "disallowed env file '$base'" ;;
      esac
      ;;
  esac

  # Skip broken symlinks or non-readable files for content checks
  [[ -r $abs && -f $abs ]] || continue

  # 2. Generic secret / token patterns (grep -I skips binary files)
  while IFS= read -r hit; do
    report_finding 'secret-pattern' "$rel" "$hit"
  done < <(grep -IEn -- "$SECRET_REGEX" "$abs" 2>/dev/null || true)

  while IFS= read -r hit; do
    report_finding 'api-key' "$rel" "$hit"
  done < <(grep -IEni -- "$API_KEY_REGEX" "$abs" 2>/dev/null || true)

  # 3. Noctalia location & machine-state sections (TOML / noctalia configs)
  if [[ $rel == *.toml || $rel == configs/noctalia/* ]]; then
    while IFS= read -r hit; do
      report_finding 'noctalia-state-pii' "$rel" "$hit"
    done < <(grep -IEn -- "$NOCTALIA_PII_REGEX" "$abs" 2>/dev/null || true)
  fi

  # 4. Editor SSH host mappings (non-markdown files)
  if [[ $rel != *.md ]]; then
    while IFS= read -r hit; do
      report_finding 'ssh-remote-platform' "$rel" "$hit"
    done < <(grep -IEn -- "$SSH_PLATFORM_REGEX" "$abs" 2>/dev/null || true)
  fi

  # 5. Hardcoded /home/<username> paths (allow explicit placeholders only)
  while IFS= read -r hit; do
    line_num="${hit%%:*}"
    line_text="${hit#*:}"
    # Extract every standalone /home/<user> occurrence on this line and flag any non-placeholder match
    while IFS= read -r raw_tok; do
      [[ -n $raw_tok ]] || continue
      token="/home/${raw_tok#*/home/}"
      if [[ ! $token =~ $SAFE_HOME_ALLOW ]]; then
        report_finding 'hardcoded-home-path' "$rel" "line $line_num: $token"
      fi
    done < <(printf '%s\n' "$line_text" | grep -Eo -- "$HOME_PATH_LINE_REGEX" || true)
  done < <(grep -IEn -- "$HOME_PATH_LINE_REGEX" "$abs" 2>/dev/null || true)

  # 6. Optional untracked local personal/employer deny-list
  if ((${#local_patterns[@]} > 0)); then
    for pat in "${local_patterns[@]}"; do
      while IFS= read -r hit; do
        report_finding 'local-deny-regex' "$rel" "$hit"
      done < <(grep -IEni -- "$pat" "$abs" 2>/dev/null || true)
    done
  fi
done < "$file_list"

if ((findings > 0)); then
  printf 'secret-scan FAILED: %d finding(s) across %d file(s).\n' "$findings" "$scanned" >&2
  exit 1
fi

printf 'secret-scan PASS: 0 findings across %d file(s)' "$scanned"
if ((${#local_patterns[@]} > 0)); then
  printf ' (including %d local deny pattern(s))' "${#local_patterns[@]}"
fi
printf '.\n'
