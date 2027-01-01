#!/bin/zsh
# shellcheck shell=bash
# Read-only checker for AI desktop apps on macOS. Uses only built-in tools.
# Never deletes, modifies, or uploads app files.

set -euo pipefail

REVEAL_TITLES=0
VERBOSE=0
SCAN_HOME="$HOME"
DATA_DIR=""
LOG_DIR=""
APP_OVERRIDE=""
LOG_OVERRIDE=""
DATA_OVERRIDE=""
CHATGPT_OVERRIDE=""
CODEX_OVERRIDE=""
HOME_OVERRIDE=""

usage() {
  printf '%s\n' "Usage: phone-home.sh [--verbose] [--reveal-titles] [--data-dir PATH] [--log-dir PATH] [--app PATH]"
  printf '%s\n' "Quit Claude Desktop and ChatGPT Desktop before scanning. Exit codes:"
  printf '%s\n' "  0  scan finished, no named traces found"
  printf '%s\n' "  1  scan finished, at least one named trace found"
  printf '%s\n' "  2  scan incomplete (permissions or unreadable files)"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --verbose) VERBOSE=1; shift ;;
    --reveal-titles) REVEAL_TITLES=1; shift ;;
    --data-dir) DATA_OVERRIDE="$2"; shift 2 ;;
    --log-dir) LOG_OVERRIDE="$2"; shift 2 ;;
    --app) APP_OVERRIDE="$2"; shift 2 ;;
    --home) HOME_OVERRIDE="$2"; shift 2 ;;
    --chatgpt-app) CHATGPT_OVERRIDE="$2"; shift 2 ;;
    --codex-dir) CODEX_OVERRIDE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) printf '%s\n' "Unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

if [[ -n "$HOME_OVERRIDE" ]]; then
  SCAN_HOME="$HOME_OVERRIDE"
fi
DATA_DIR="${SCAN_HOME}/Library/Application Support/Claude"
LOG_DIR="${SCAN_HOME}/Library/Logs/Claude"
CODEX_DIR="${SCAN_HOME}/.codex"
if [[ -n "$DATA_OVERRIDE" ]]; then
  DATA_DIR="$DATA_OVERRIDE"
fi
if [[ -n "$CODEX_OVERRIDE" ]]; then
  CODEX_DIR="$CODEX_OVERRIDE"
fi

shorten() {
  local path="$1"
  if [[ "$path" == "$HOME" ]]; then
    printf '%s\n' "~"
  elif [[ "$path" == "$HOME"/* ]]; then
    printf '%s\n' "~${path#"$HOME"}"
  else
    printf '%s\n' "$path"
  fi
}

DETAILS=()
detail() {
  DETAILS+=("$1")
}

FOUND=0
INCOMPLETE=0
APP_FOUND=0
DATA_PRESENT=0
DATA_READABLE=0
DATA_DENIED=0
VERSION=""
APP_PATH=""
VERSION_FOUND=0
UMBER_FOUND=0
SUMMIT_FOUND=0
SIFT_FOUND=0
RELATED_FOUND=0
CHATGPT_APP_FOUND=0
CHATGPT_VERSION=""
CHATGPT_BUNDLE=""
CHATGPT_VERSION_FOUND=0
CHATGPT_VERSION_UNCHECKED=0
SNAPSHOT_FOUND=0
SNAPSHOT_UNCHECKED=0
SNAPSHOT_COUNT=0
SETTINGS_UNCHECKED=0

if [[ -t 1 ]]; then
  GREEN="$(printf '\033[32m')"
  RED="$(printf '\033[31m')"
  ORANGE="$(printf '\033[33m')"
  RESET="$(printf '\033[0m')"
else
  GREEN=""
  RED=""
  ORANGE=""
  RESET=""
fi

mark() {
  local state="$1"
  local name="$2"
  local clear_word="$3"
  local found_word="$4"
  if [[ "$state" == "found" ]]; then
    if [[ -n "$RED" ]]; then
      printf '%s❌%s %s: %s\n' "$RED" "$RESET" "$name" "$found_word"
    else
      printf '❌ %s: %s\n' "$name" "$found_word"
    fi
  elif [[ "$state" == "unchecked" ]]; then
    if [[ -n "$ORANGE" ]]; then
      printf '%s⚠️%s %s: couldn'"'"'t check\n' "$ORANGE" "$RESET" "$name"
    else
      printf '⚠️ %s: couldn'"'"'t check\n' "$name"
    fi
  else
    if [[ -n "$GREEN" ]]; then
      printf '%s✅%s %s: %s\n' "$GREEN" "$RESET" "$name" "$clear_word"
    else
      printf '✅ %s: %s\n' "$name" "$clear_word"
    fi
  fi
}

row_state() {
  local found="$1"
  if [[ "$found" -eq 1 ]]; then
    printf 'found'
  elif [[ "$DATA_DENIED" -eq 1 ]]; then
    printf 'unchecked'
  else
    printf 'clear'
  fi
}

if [[ -n "$LOG_OVERRIDE" ]]; then
  LOG_DIR="$LOG_OVERRIDE"
fi

if pgrep -x Claude >/dev/null 2>&1; then
  detail "Claude Desktop looks open. Quit it before scanning."
fi
if pgrep -x ChatGPT >/dev/null 2>&1; then
  detail "ChatGPT Desktop looks open. Quit it before scanning."
fi

if [[ -n "$APP_OVERRIDE" ]]; then
  CANDIDATES=("$APP_OVERRIDE")
elif [[ -n "$HOME_OVERRIDE" ]]; then
  CANDIDATES=("${SCAN_HOME}/Applications/Claude.app")
else
  CANDIDATES=("/Applications/Claude.app" "${HOME}/Applications/Claude.app")
fi

for candidate in "${CANDIDATES[@]}"; do
  if [[ -f "$candidate/Contents/Info.plist" ]]; then
    APP_FOUND=1
    APP_PATH="$candidate"
    VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    if [[ -z "$VERSION" ]]; then
      VERSION="$(/usr/bin/plutil -extract CFBundleVersion raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    fi
    detail "App: $(shorten "$candidate")"
    detail "Version: ${VERSION:-unknown}"
    break
  fi
done
if [[ "$APP_FOUND" -eq 0 ]]; then
  detail "Claude.app was not found in /Applications or ~/Applications."
fi

version_affected() {
  local v="$1"
  local patch=""
  case "$v" in
    19.28495.*|19.56994.*) return 0 ;;
    20.5529.0) return 0 ;;
    19.39161.*)
      patch="${v##*.}"
      [[ "$patch" -le 7 ]] && return 0
      ;;
    20.3155.*)
      patch="${v##*.}"
      [[ "$patch" -le 1 ]] && return 0
      ;;
  esac
  return 1
}

summit_likely() {
  local v="$1"
  case "$v" in
    20.10192.*|20.10767.*) return 1 ;;
    19.*|20.3155.*) return 0 ;;
  esac
  return 1
}

if [[ -n "$VERSION" ]] && version_affected "$VERSION"; then
  VERSION_FOUND=1
  FOUND=1
  detail "This version is in a documented Umber Finch range. Update Claude Desktop."
elif [[ -n "$VERSION" ]] && summit_likely "$VERSION"; then
  VERSION_FOUND=1
  FOUND=1
  detail "This version may still bundle Glistening Summit. 20.10192.0 and later dropped it."
elif [[ -n "$VERSION" ]]; then
  detail "This version is outside the documented Umber Finch and Glistening Summit ranges."
fi

RESOURCES=""
if [[ "$APP_FOUND" -eq 1 ]]; then
  RESOURCES="$APP_PATH/Contents/Resources"
fi

contains_file() {
  local file="$1"
  local needle="$2"
  [[ -f "$file" ]] || return 1
  /usr/bin/grep -a -F -q -- "$needle" "$file"
}

UMBER_CODE=0
UMBER_STARTED=0
UMBER_ACTIVATED=0
UMBER_RAN=0
if [[ -n "$RESOURCES" ]]; then
  if [[ -f "$RESOURCES/umber-finch.bin" ]]; then
    UMBER_CODE=1
    detail "Loose umber-finch.bin is present."
  fi
  if [[ -f "$RESOURCES/app.asar" ]]; then
    if contains_file "$RESOURCES/app.asar" "umber-finch.bin" || contains_file "$RESOURCES/app.asar" "umberFinchAsk" || contains_file "$RESOURCES/app.asar" "umber-finch"; then
      UMBER_CODE=1
      detail "app.asar contains Umber Finch markers."
    else
      detail "app.asar has no Umber Finch markers."
    fi
  fi
fi

if [[ -d "$DATA_DIR" ]]; then
  DATA_PRESENT=1
  if ls "$DATA_DIR" >/dev/null 2>&1; then
    DATA_READABLE=1
  else
    DATA_DENIED=1
    INCOMPLETE=1
    detail "Could not read $(shorten "$DATA_DIR"). Open System Settings → Privacy & Security → Full Disk Access, add Terminal or your shell, then scan again. You can also pass --data-dir."
  fi
else
  detail "Data folder not found: $(shorten "$DATA_DIR")"
fi

record_has_data() {
  local file="$1"
  local body=""
  [[ -f "$file" ]] || return 1
  body="$(/usr/bin/tr -d '[:space:]' < "$file" 2>/dev/null || true)"
  [[ -n "$body" && "$body" != "{}" && "$body" != '{"__internal__":{}}' ]]
}

if [[ "$DATA_READABLE" -eq 1 ]]; then
  for name in umber-finch umber-finch-2 umber-finch-3; do
    file=""
    if [[ -f "$DATA_DIR/${name}.json" ]]; then
      file="$DATA_DIR/${name}.json"
    elif [[ -f "$DATA_DIR/${name}" ]]; then
      file="$DATA_DIR/${name}"
    fi
    if [[ -n "$file" ]]; then
      if record_has_data "$file"; then
        detail "${name}: has data"
        case "$name" in
          umber-finch) UMBER_STARTED=1 ;;
          umber-finch-2) UMBER_ACTIVATED=1 ;;
          umber-finch-3) UMBER_RAN=1 ;;
        esac
      else
        detail "${name}: present but empty or unreadable"
      fi
    fi
  done
fi

if [[ -d "$LOG_DIR" ]]; then
  if /usr/bin/grep -a -R -F -q -- "[umber-finch] worker forked" "$LOG_DIR" 2>/dev/null; then
    UMBER_ACTIVATED=1
    detail "Logs show [umber-finch] worker forked."
  elif /usr/bin/grep -a -R -F -q -- "[umber-finch]" "$LOG_DIR" 2>/dev/null; then
    UMBER_STARTED=1
    detail "Logs mention umber-finch."
  fi
fi

if [[ "$UMBER_RAN" -eq 1 || "$UMBER_ACTIVATED" -eq 1 || "$UMBER_STARTED" -eq 1 || "$UMBER_CODE" -eq 1 ]]; then
  UMBER_FOUND=1
  FOUND=1
fi

SUMMIT_CODE=0
SUMMIT_STARTED=0
SUMMIT_LAST=0
ION=""
if [[ -n "$RESOURCES" ]]; then
  if [[ -f "$RESOURCES/ion-dist.asar" ]]; then
    ION="$RESOURCES/ion-dist.asar"
  elif [[ -f "$RESOURCES/app.asar.unpacked/ion-dist.asar" ]]; then
    ION="$RESOURCES/app.asar.unpacked/ion-dist.asar"
  fi
fi
if [[ -n "$ION" ]]; then
  if contains_file "$ION" "cai_glistening_summit" || contains_file "$ION" "SendBrowserReport"; then
    SUMMIT_CODE=1
    detail "ion-dist.asar contains Glistening Summit identifiers."
  fi
  if contains_file "$ION" "console_mellow_thicket" || contains_file "$ION" "verification_portal_dapper_pebble"; then
    RELATED_FOUND=1
    FOUND=1
    detail "Related sibling flags are present."
  fi
  if contains_file "$ION" "js.hcaptcha.com" || contains_file "$ION" "browser_report"; then
    RELATED_FOUND=1
    FOUND=1
    detail "browser_report or hCaptcha markers are present."
  fi
fi

if [[ "$DATA_READABLE" -eq 1 ]]; then
  LEVELDB="$DATA_DIR/Local Storage/leveldb"
  if [[ -d "$LEVELDB" ]]; then
    if /usr/bin/grep -a -R -F -q -- "cai_glistening_summit.next" "$LEVELDB" 2>/dev/null; then
      SUMMIT_STARTED=1
      detail "Local storage contains cai_glistening_summit.next."
    fi
    if /usr/bin/grep -a -R -F -q -- "cai_glistening_summit.last" "$LEVELDB" 2>/dev/null; then
      SUMMIT_LAST=1
      detail "Local storage contains cai_glistening_summit.last."
    fi
  fi
fi

if [[ "$SUMMIT_LAST" -eq 1 || "$SUMMIT_STARTED" -eq 1 || "$SUMMIT_CODE" -eq 1 ]]; then
  SUMMIT_FOUND=1
  FOUND=1
fi

SIFT_CODE=0
SIFT_SCRIPT=0
SIFT_BEACONS=0
if [[ -n "$ION" ]]; then
  if contains_file "$ION" "siftBeaconKey" || contains_file "$ION" "siftCdnHost" || contains_file "$ION" "s-cdn.anthropic.com"; then
    SIFT_CODE=1
    detail "ion-dist.asar contains Sift configuration."
  fi
fi

CACHE_DIRS=()
if [[ "$DATA_READABLE" -eq 1 ]]; then
  for dir in \
    "$DATA_DIR/Cache.noindex/Cache_Data" \
    "$DATA_DIR/Cache/Cache_Data"
  do
    [[ -d "$dir" ]] && CACHE_DIRS+=("$dir")
  done
  if [[ ${#CACHE_DIRS[@]} -eq 0 ]]; then
    for dir in "$DATA_DIR/Cache.noindex" "$DATA_DIR/Cache"; do
      [[ -d "$dir" ]] && CACHE_DIRS+=("$dir")
    done
  fi
  if [[ -d "$DATA_DIR/Partitions" ]]; then
    for part in "$DATA_DIR/Partitions"/*; do
      [[ -d "$part" ]] || continue
      [[ -d "$part/Cache/Cache_Data" ]] && CACHE_DIRS+=("$part/Cache/Cache_Data")
      [[ -d "$part/Cache.noindex/Cache_Data" ]] && CACHE_DIRS+=("$part/Cache.noindex/Cache_Data")
    done
  fi
fi

SEEN_CACHE=""
for dir in "${CACHE_DIRS[@]+"${CACHE_DIRS[@]}"}"; do
  inode="$(/usr/bin/stat -f '%d:%i' "$dir" 2>/dev/null || printf '%s' "$dir")"
  case " $SEEN_CACHE " in
    *" $inode "*) continue ;;
  esac
  SEEN_CACHE="$SEEN_CACHE $inode"
  if /usr/bin/grep -a -R -F -q -- "s-cdn.anthropic.com/s.js" "$dir" 2>/dev/null \
    || /usr/bin/grep -a -R -F -q -- "s-cdn.anthropic.com/js/s-" "$dir" 2>/dev/null; then
    SIFT_SCRIPT=1
    detail "Sift script is cached."
  fi
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    SIFT_BEACONS=$((SIFT_BEACONS + 1))
    date_line="$(/usr/bin/strings "$hit" | /usr/bin/grep -E -i '^date:' | /usr/bin/head -n 1 || true)"
    detail "Beacon: $(shorten "$hit") ${date_line}"
    if [[ "$REVEAL_TITLES" -eq 1 ]]; then
      title_raw="$(/usr/bin/strings "$hit" | /usr/bin/grep -o 't=[^&[:space:]]*' | /usr/bin/head -n 1 || true)"
      if [[ -n "$title_raw" ]]; then
        encoded="${title_raw#t=}"
        decoded="$(printf '%s' "$encoded" | /usr/bin/perl -pe 's/\+/ /g; s/%([0-9A-Fa-f]{2})/chr hex $1/eg')"
        detail "Title: $decoded"
      fi
    fi
  done < <(/usr/bin/grep -a -R -l -F -- "s-cdn.anthropic.com/images/" "$dir" 2>/dev/null || true)
done

if [[ "$SIFT_BEACONS" -gt 0 ]]; then
  detail "Beacon count: $SIFT_BEACONS"
  if [[ "$REVEAL_TITLES" -eq 0 ]]; then
    detail "Titles hidden. Re-run with --reveal-titles to show them."
  fi
fi

SSID=0
if [[ "$DATA_READABLE" -eq 1 ]]; then
  for db in "$DATA_DIR/Cookies" "$DATA_DIR/Network/Cookies"; do
    if [[ -f "$db" ]]; then
      count="$(/usr/bin/sqlite3 "file:${db}?mode=ro&immutable=1" "SELECT count(*) FROM cookies WHERE name='__ssid';" 2>/dev/null || true)"
      if [[ "$count" =~ ^[0-9]+$ && "$count" -gt 0 ]]; then
        SSID=1
        detail "__ssid cookie is present. The value is hidden."
      fi
    fi
  done
fi

if [[ "$SIFT_BEACONS" -gt 0 || "$SIFT_SCRIPT" -eq 1 || "$SSID" -eq 1 || "$SIFT_CODE" -eq 1 ]]; then
  SIFT_FOUND=1
  FOUND=1
fi

chatgpt_affected() {
  local v="$1"
  local major="" minor="" patch=""
  major="${v%%.*}"
  local rest="${v#*.}"
  minor="${rest%%.*}"
  patch="${rest#*.}"
  patch="${patch%%.*}"
  [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ && "$patch" =~ ^[0-9]+$ ]] || return 1
  if [[ "$major" -gt 26 ]]; then return 0; fi
  if [[ "$major" -lt 26 ]]; then return 1; fi
  if [[ "$minor" -gt 601 ]]; then return 0; fi
  if [[ "$minor" -lt 601 ]]; then return 1; fi
  [[ "$patch" -ge 20914 ]]
}

if [[ -n "$CHATGPT_OVERRIDE" ]]; then
  CHATGPT_CANDIDATES=("$CHATGPT_OVERRIDE")
elif [[ -n "$HOME_OVERRIDE" ]]; then
  CHATGPT_CANDIDATES=("${SCAN_HOME}/Applications/ChatGPT.app")
else
  CHATGPT_CANDIDATES=("/Applications/ChatGPT.app" "${HOME}/Applications/ChatGPT.app")
fi

for candidate in "${CHATGPT_CANDIDATES[@]}"; do
  if [[ -f "$candidate/Contents/Info.plist" ]]; then
    CHATGPT_APP_FOUND=1
    CHATGPT_VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    if [[ -z "$CHATGPT_VERSION" ]]; then
      CHATGPT_VERSION="$(/usr/bin/plutil -extract CFBundleVersion raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    fi
    CHATGPT_BUNDLE="$(/usr/bin/plutil -extract CFBundleIdentifier raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    detail "ChatGPT app: $(shorten "$candidate")"
    detail "ChatGPT version: ${CHATGPT_VERSION:-unknown}"
    detail "ChatGPT bundle id: ${CHATGPT_BUNDLE:-unknown}"
    break
  fi
done
if [[ "$CHATGPT_APP_FOUND" -eq 0 ]]; then
  detail "ChatGPT.app was not found in /Applications or ~/Applications."
elif [[ -z "$CHATGPT_VERSION" ]]; then
  CHATGPT_VERSION_UNCHECKED=1
  INCOMPLETE=1
  detail "ChatGPT Desktop is installed, but its version could not be read."
elif chatgpt_affected "$CHATGPT_VERSION"; then
  CHATGPT_VERSION_FOUND=1
  FOUND=1
  detail "This ChatGPT version is at or after 26.601.20914, the earliest inspected build with the raw-diff analytics code. 26.527.60818 did not contain it. No fixed client version has been published."
else
  detail "This ChatGPT version is before 26.601.20914. Builds from June 2026 onward had the bug. No fixed client version has been published."
fi

SNAPSHOT_DIR="$CODEX_DIR/turn-diff-snapshots/checkpoints"
SECRET_LINES=()
if [[ -d "$SNAPSHOT_DIR" ]]; then
  if ls "$SNAPSHOT_DIR" >/dev/null 2>&1; then
    SNAPSHOT_COUNT="$(/usr/bin/find "$SNAPSHOT_DIR" -type f 2>/dev/null | /usr/bin/wc -l | /usr/bin/tr -d ' ')"
    if [[ "$SNAPSHOT_COUNT" =~ ^[0-9]+$ && "$SNAPSHOT_COUNT" -gt 0 ]]; then
      SNAPSHOT_FOUND=1
      FOUND=1
      first_date="$(/usr/bin/find "$SNAPSHOT_DIR" -type f -exec /usr/bin/stat -f '%Sm' -t '%Y-%m-%d' {} \; 2>/dev/null | /usr/bin/sort | /usr/bin/head -n 1 || true)"
      last_date="$(/usr/bin/find "$SNAPSHOT_DIR" -type f -exec /usr/bin/stat -f '%Sm' -t '%Y-%m-%d' {} \; 2>/dev/null | /usr/bin/sort | /usr/bin/tail -n 1 || true)"
      detail "Saved ChatGPT snapshots: $SNAPSHOT_COUNT"
      if [[ -n "$first_date" && -n "$last_date" ]]; then
        if [[ "$first_date" == "$last_date" ]]; then
          detail "Snapshot date: $first_date"
        else
          detail "Snapshot dates run from $first_date to $last_date"
        fi
      fi
      while IFS= read -r snap; do
        [[ -z "$snap" ]] && continue
        types=""
        base="$(basename "$snap")"
        case "$base" in
          *.pem|*.key|*.PEM|*.KEY) types="key file name" ;;
        esac
        if /usr/bin/grep -a -E -q -- '^[+-]?[A-Z][A-Z0-9_]+=[^[:space:]]+' "$snap" 2>/dev/null; then
          types="${types:+$types, }.env-style assignment"
        fi
        if /usr/bin/grep -a -E -q -- 'AKIA[0-9A-Z]{16}' "$snap" 2>/dev/null; then
          types="${types:+$types, }AWS access key"
        fi
        if /usr/bin/grep -a -E -q -- 'sk-[A-Za-z0-9_-]{8,}' "$snap" 2>/dev/null; then
          types="${types:+$types, }OpenAI key"
        fi
        if /usr/bin/grep -a -E -q -- 'ghp_[A-Za-z0-9]{8,}|github_pat_[A-Za-z0-9_]{8,}' "$snap" 2>/dev/null; then
          types="${types:+$types, }GitHub token"
        fi
        if /usr/bin/grep -a -E -q -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' "$snap" 2>/dev/null; then
          types="${types:+$types, }private key"
        fi
        if [[ -n "$types" ]]; then
          SECRET_LINES+=("$(shorten "$snap"): $types")
        fi
      done < <(/usr/bin/find "$SNAPSHOT_DIR" -type f 2>/dev/null || true)
      if [[ ${#SECRET_LINES[@]} -gt 0 ]]; then
        detail "Secret-looking content in ${#SECRET_LINES[@]} snapshot file(s). Values are never shown."
        if [[ "$REVEAL_TITLES" -eq 1 ]]; then
          for line in "${SECRET_LINES[@]}"; do
            detail "$line"
          done
        else
          detail "Snapshot file names and secret types hidden. Re-run with --reveal-titles to show them."
        fi
        detail "Rotate any keys listed. You can delete the snapshots yourself. This script does not delete them."
      else
        detail "No secret-looking content was found in the saved snapshots. You can delete the snapshots yourself."
      fi
    else
      detail "ChatGPT snapshot folder is present but empty. An empty folder is not proof that nothing was sent."
    fi
  else
    SNAPSHOT_UNCHECKED=1
    INCOMPLETE=1
    detail "Could not read $(shorten "$SNAPSHOT_DIR"). Open System Settings → Privacy & Security → Full Disk Access, then scan again."
  fi
else
  detail "No ChatGPT snapshot folder at $(shorten "$SNAPSHOT_DIR"). Snapshots are kept about seven days, so absence is not proof nothing was sent."
fi

CONFIG="$CODEX_DIR/config.toml"
REVIEW_MODE=""
if [[ -f "$CONFIG" ]]; then
  if [[ -r "$CONFIG" ]]; then
    if /usr/bin/awk '
      BEGIN { section=""; found=0 }
      /^[[:space:]]*#/ { next }
      /^[[:space:]]*\[/ {
        section=$0
        gsub(/^[[:space:]]*\[/, "", section)
        gsub(/\][[:space:]]*$/, "", section)
        next
      }
      section=="analytics" && $0 ~ /^[[:space:]]*enabled[[:space:]]*=[[:space:]]*false/ { found=1 }
      END { exit found ? 0 : 1 }
    ' "$CONFIG"; then
      detail "[analytics] enabled = false is set in $(shorten "$CONFIG")."
    else
      detail "[analytics] enabled = false is not set in $(shorten "$CONFIG")."
    fi
    REVIEW_MODE="$(/usr/bin/awk -F= '
      /^[[:space:]]*#/ { next }
      $1 ~ /^[[:space:]]*git-review-mode[[:space:]]*$/ || $1 ~ /^[[:space:]]*git_review_mode[[:space:]]*$/ {
        value=$2
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
        gsub(/^["'\'']|["'\'']$/, "", value)
        print value
        exit
      }
    ' "$CONFIG")"
    if [[ -n "$REVIEW_MODE" ]]; then
      detail "git-review-mode: $REVIEW_MODE"
    else
      detail "git-review-mode is not present in config.toml."
    fi
    detail "The analytics switch did not stop the ChatGPT Desktop upload in the published test."
  else
    SETTINGS_UNCHECKED=1
    INCOMPLETE=1
    detail "Could not read $(shorten "$CONFIG")."
  fi
else
  detail "No Codex config at $(shorten "$CONFIG")."
fi

FOUND_COUNT=0
[[ "$VERSION_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$UMBER_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$SUMMIT_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$SIFT_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$RELATED_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$CHATGPT_VERSION_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$SNAPSHOT_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))

printf '%s\n' "Claude Desktop"
if [[ "$APP_FOUND" -eq 0 ]]; then
  mark clear "Installed version" "not installed" "update needed"
elif [[ "$VERSION_FOUND" -eq 1 ]]; then
  mark found "Installed version" "up to date" "update needed"
else
  mark clear "Installed version" "up to date" "update needed"
fi
mark "$(row_state "$UMBER_FOUND")" "Umber Finch" "not found" "found"
mark "$(row_state "$SUMMIT_FOUND")" "Glistening Summit" "not found" "found"
mark "$(row_state "$SIFT_FOUND")" "Sift" "not found" "found"
if [[ "$RELATED_FOUND" -eq 1 ]]; then
  mark found "Related markers" "not found" "found"
else
  mark clear "Related markers" "not found" "found"
fi

printf '%s\n' "ChatGPT Desktop"
if [[ "$CHATGPT_APP_FOUND" -eq 0 ]]; then
  mark clear "Installed app" "not installed" "affected build"
elif [[ "$CHATGPT_VERSION_UNCHECKED" -eq 1 ]]; then
  mark unchecked "Installed app" "not affected" "affected build"
elif [[ "$CHATGPT_VERSION_FOUND" -eq 1 ]]; then
  mark found "Installed app" "not affected" "affected build"
else
  mark clear "Installed app" "not affected" "affected build"
fi
if [[ "$SNAPSHOT_UNCHECKED" -eq 1 ]]; then
  mark unchecked "Diff snapshots" "not found" "found"
elif [[ "$SNAPSHOT_FOUND" -eq 1 ]]; then
  mark found "Diff snapshots" "not found" "found"
else
  mark clear "Diff snapshots" "not found" "found"
fi
if [[ "$SETTINGS_UNCHECKED" -eq 1 ]]; then
  mark unchecked "Settings" "noted" "noted"
else
  mark clear "Settings" "noted" "noted"
fi

if [[ "$INCOMPLETE" -eq 1 && "$FOUND_COUNT" -eq 0 ]]; then
  printf '%s\n' "Some checks couldn't run. Open System Settings → Privacy & Security → Full Disk Access, then scan again."
elif [[ "$FOUND_COUNT" -eq 0 && "$APP_FOUND" -eq 0 && "$DATA_PRESENT" -eq 0 && "$CHATGPT_APP_FOUND" -eq 0 ]]; then
  printf '%s\n' "Neither desktop app is on this Mac, so there's nothing to worry about."
elif [[ "$FOUND_COUNT" -eq 0 ]]; then
  printf '%s\n' "No phone-home traces found on this Mac"
else
  SUMMARY=""
  if [[ "$VERSION_FOUND" -eq 1 || "$UMBER_FOUND" -eq 1 || "$SUMMIT_FOUND" -eq 1 ]]; then
    SUMMARY="Update Claude to remove the hidden checks."
  fi
  if [[ "$SIFT_FOUND" -eq 1 ]]; then
    SUMMARY="${SUMMARY:+$SUMMARY }Anthropic says it's stopping this and deleting the data. Restart Claude Desktop."
  fi
  if [[ "$SNAPSHOT_FOUND" -eq 1 ]]; then
    SUMMARY="${SUMMARY:+$SUMMARY }Rotate any keys listed in the snapshot details. You can delete the snapshots yourself."
  elif [[ "$CHATGPT_VERSION_FOUND" -eq 1 ]]; then
    SUMMARY="${SUMMARY:+$SUMMARY }OpenAI says it disabled the ChatGPT Desktop upload and its servers discard these events. No fixed client version has been published."
  fi
  if [[ -z "$SUMMARY" ]]; then
    SUMMARY="Open the details for what was found."
  fi
  printf 'Found %s of 8. %s\n' "$FOUND_COUNT" "$SUMMARY"
fi

if [[ "$VERBOSE" -eq 1 ]]; then
  printf '\n'
  for line in "${DETAILS[@]+"${DETAILS[@]}"}"; do
    printf '%s\n' "$line"
  done
  printf '\n'
  printf '%s\n' "Anthropic's response:"
  printf '%s\n' "  Anthropic says it unintentionally sent chat, project, and artifact titles to Sift, and in limited cases mobile location data. Full conversations were not shared. Anthropic says it is fixing the issue for all users, and that Sift is deleting the relevant data."
  printf '%s\n' "  Claude Desktop, all plans: June 2024 to December 2026."
  printf '%s\n' "  https://support.claude.com/en/articles/19350237-chat-titles-and-location-data-erroneously-shared-with-our-fraud-prevention-provider"
  printf '%s\n' "  If you use the Claude mobile app, Anthropic says it should be version 1.260709 or later."
  printf '\n'
  printf '%s\n' "Found by:"
  printf '%s\n' "  Umber Finch: https://github.com/LiteLoaderCC/claude-risk-control-report"
  printf '%s\n' "  Glistening Summit: https://github.com/LiteLoaderCC/claude-risk-control-report"
  printf '%s\n' "  Sift: https://github.com/LiteLoaderCC/claude-risk-control-report"
  printf '%s\n' "  Sift cache evidence: https://github.com/DavidBellamy/claude-sift-beacon-evidence"
  printf '%s\n' "  ChatGPT Desktop: https://mooth.ai/blog/chatgpt-desktop-privacy-switch-bypass"
  printf '%s\n' "Vendor responses:"
  printf '%s\n' "  Anthropic: https://support.claude.com/en/articles/19350237-chat-titles-and-location-data-erroneously-shared-with-our-fraud-prevention-provider"
  printf '%s\n' "  OpenAI, as reported by The Decoder: https://the-decoder.com/openais-desktop-app-kept-sending-local-code-to-its-servers-despite-privacy-opt-outs/"
  printf '%s\n' "Cross-checked against:"
  printf '%s\n' "  https://github.com/LayoutXML/Umber-Finch-check"
  printf '%s\n' "  https://github.com/curtis-arch/ant-scan"
  printf '%s\n' "  https://github.com/msuiche/claude-inspector"
  printf '%s\n' "  https://blog.authon.dev/chatgpt-desktop-privacy-settings-code-upload-git-diffs"
  printf '%s\n' "  https://hol.org/blog/chatgpt-desktop-code-upload"
fi

if [[ "$INCOMPLETE" -eq 1 ]]; then
  exit 2
fi
if [[ "$FOUND" -eq 1 ]]; then
  exit 1
fi
exit 0
