#!/bin/zsh
# shellcheck shell=bash
# Read-only Claude Desktop checker for macOS. Uses only built-in tools.
# Never deletes, modifies, or uploads Claude files.

set -euo pipefail

REVEAL_TITLES=0
VERBOSE=0
DATA_DIR="${HOME}/Library/Application Support/Claude"
LOG_DIR="${HOME}/Library/Logs/Claude"
APP_OVERRIDE=""
LOG_OVERRIDE=""

usage() {
  printf '%s\n' "Usage: check.sh [--verbose] [--reveal-titles] [--data-dir PATH] [--log-dir PATH] [--app PATH]"
  printf '%s\n' "Quit Claude Desktop before scanning. Exit codes:"
  printf '%s\n' "  0  scan finished, no named traces found"
  printf '%s\n' "  1  scan finished, at least one named trace found"
  printf '%s\n' "  2  scan incomplete (permissions or unreadable files)"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --verbose) VERBOSE=1; shift ;;
    --reveal-titles) REVEAL_TITLES=1; shift ;;
    --data-dir) DATA_DIR="$2"; shift 2 ;;
    --log-dir) LOG_OVERRIDE="$2"; shift 2 ;;
    --app) APP_OVERRIDE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) printf '%s\n' "Unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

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

if [[ -n "$APP_OVERRIDE" ]]; then
  CANDIDATES=("$APP_OVERRIDE")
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

FOUND_COUNT=0
[[ "$VERSION_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$UMBER_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$SUMMIT_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$SIFT_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))
[[ "$RELATED_FOUND" -eq 1 ]] && FOUND_COUNT=$((FOUND_COUNT + 1))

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

if [[ "$INCOMPLETE" -eq 1 && "$FOUND_COUNT" -eq 0 ]]; then
  printf '%s\n' "Some checks couldn't run. Open System Settings → Privacy & Security → Full Disk Access, then scan again."
elif [[ "$FOUND_COUNT" -eq 0 && "$APP_FOUND" -eq 0 && "$DATA_PRESENT" -eq 0 ]]; then
  printf '%s\n' "Claude Desktop isn't on this Mac, so there's nothing to worry about."
elif [[ "$FOUND_COUNT" -eq 0 ]]; then
  printf '%s\n' "No Claude tracking found on this Mac"
else
  SUMMARY=""
  if [[ "$VERSION_FOUND" -eq 1 || "$UMBER_FOUND" -eq 1 || "$SUMMIT_FOUND" -eq 1 ]]; then
    SUMMARY="Update Claude to remove the hidden checks."
  fi
  if [[ "$SIFT_FOUND" -eq 1 ]]; then
    SUMMARY="${SUMMARY:+$SUMMARY }Sift is still in current versions; updating won't remove it."
  fi
  if [[ -z "$SUMMARY" ]]; then
    SUMMARY="Open the details for what was found."
  fi
  printf 'Found %s of 5. %s\n' "$FOUND_COUNT" "$SUMMARY"
fi

if [[ "$VERBOSE" -eq 1 ]]; then
  printf '\n'
  for line in "${DETAILS[@]+"${DETAILS[@]}"}"; do
    printf '%s\n' "$line"
  done
  printf '\n'
  printf '%s\n' "Found by:"
  printf '%s\n' "  Umber Finch: https://github.com/LiteLoaderCC/claude-risk-control-report"
  printf '%s\n' "  Glistening Summit: https://github.com/LiteLoaderCC/claude-risk-control-report"
  printf '%s\n' "  Sift: https://github.com/LiteLoaderCC/claude-risk-control-report"
  printf '%s\n' "  Sift cache evidence: https://github.com/DavidBellamy/claude-sift-beacon-evidence"
  printf '%s\n' "Cross-checked against:"
  printf '%s\n' "  https://github.com/LayoutXML/Umber-Finch-check"
  printf '%s\n' "  https://github.com/curtis-arch/ant-scan"
  printf '%s\n' "  https://github.com/msuiche/claude-inspector"
fi

if [[ "$INCOMPLETE" -eq 1 ]]; then
  exit 2
fi
if [[ "$FOUND" -eq 1 ]]; then
  exit 1
fi
exit 0
