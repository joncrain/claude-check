#!/bin/zsh
# shellcheck shell=bash
# Read-only Claude Desktop checker for macOS. Uses only built-in tools.
# Never deletes, modifies, or uploads Claude files.

set -euo pipefail

REVEAL_TITLES=0
DATA_DIR="${HOME}/Library/Application Support/Claude"
LOG_DIR="${HOME}/Library/Logs/Claude"
APP_OVERRIDE=""
LOG_OVERRIDE=""

usage() {
  printf '%s\n' "Usage: check.sh [--reveal-titles] [--data-dir PATH] [--log-dir PATH] [--app PATH]"
  printf '%s\n' "Quit Claude Desktop before scanning. Exit codes:"
  printf '%s\n' "  0  scan finished, no named traces found"
  printf '%s\n' "  1  scan finished, at least one named trace found"
  printf '%s\n' "  2  scan incomplete (permissions or unreadable files)"
  printf '%s\n' "  3  Claude.app and leftover data were both missing"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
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

FOUND=0
INCOMPLETE=0
APP_FOUND=0
DATA_READABLE=0
VERSION=""
APP_PATH=""

printf '%s\n' "Claude Desktop local check"
printf '%s\n' "Read-only. Nothing is deleted, changed, or uploaded."
printf '%s\n' "Quit Claude before scanning so cache and storage files are not mid-write."
if pgrep -x Claude >/dev/null 2>&1; then
  printf '%s\n' "Claude Desktop looks open right now."
fi
printf '\n'

printf '%s\n' "INSTALLED APP"
if [[ -n "$APP_OVERRIDE" ]]; then
  CANDIDATES=("$APP_OVERRIDE")
else
  CANDIDATES=("/Applications/Claude.app" "${HOME}/Applications/Claude.app")
fi
if [[ -n "$LOG_OVERRIDE" ]]; then
  LOG_DIR="$LOG_OVERRIDE"
fi

for candidate in "${CANDIDATES[@]}"; do
  if [[ -f "$candidate/Contents/Info.plist" ]]; then
    APP_FOUND=1
    APP_PATH="$candidate"
    VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    if [[ -z "$VERSION" ]]; then
      VERSION="$(/usr/bin/plutil -extract CFBundleVersion raw "$candidate/Contents/Info.plist" 2>/dev/null || true)"
    fi
    printf '  path: %s\n' "$(shorten "$candidate")"
    printf '  version: %s\n' "${VERSION:-unknown}"
    break
  fi
done
if [[ "$APP_FOUND" -eq 0 ]]; then
  printf '%s\n' "  Claude.app was not found in /Applications or ~/Applications."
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

if [[ -n "$VERSION" ]] && version_affected "$VERSION"; then
  printf '%s\n' "  Umber Finch range: yes. Update Claude Desktop."
  printf '%s\n' "  Anthropic names 20.3155.2 (stable), 19.39161.8 (staggered), and 20.9373.0+ (latest)."
  FOUND=1
elif [[ "$VERSION" == 20.3155.2 ]]; then
  printf '%s\n' "  Umber Finch range: no. Glistening Summit was still bundled in 20.3155.2; 20.10192.0+ dropped it."
elif [[ -n "$VERSION" ]]; then
  printf '%s\n' "  Umber Finch range: no for the documented series. File checks still run."
fi
printf '%s\n' "  Sift configuration was still present in 20.10192.1 when researchers last checked."
printf '\n'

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

printf '%s\n' "UMBER FINCH"
UMBER_CODE=0
UMBER_STARTED=0
UMBER_ACTIVATED=0
UMBER_RAN=0
if [[ -n "$RESOURCES" ]]; then
  if [[ -f "$RESOURCES/umber-finch.bin" ]]; then
    UMBER_CODE=1
    printf '%s\n' "  loose umber-finch.bin: present"
  fi
  if [[ -f "$RESOURCES/app.asar" ]]; then
    if contains_file "$RESOURCES/app.asar" "umber-finch.bin" || contains_file "$RESOURCES/app.asar" "umberFinchAsk" || contains_file "$RESOURCES/app.asar" "umber-finch"; then
      UMBER_CODE=1
      printf '%s\n' "  app.asar markers: present"
    else
      printf '%s\n' "  app.asar markers: not found"
    fi
  fi
fi

if [[ -d "$DATA_DIR" ]]; then
  if ls "$DATA_DIR" >/dev/null 2>&1; then
    DATA_READABLE=1
  else
    INCOMPLETE=1
    printf '  could not read %s\n' "$(shorten "$DATA_DIR")"
    printf '%s\n' "  Grant Full Disk Access in System Settings → Privacy & Security, or pass --data-dir."
  fi
else
  printf '  data folder not found: %s\n' "$(shorten "$DATA_DIR")"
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
        printf '  %s: has data\n' "$name"
        case "$name" in
          umber-finch) UMBER_STARTED=1 ;;
          umber-finch-2) UMBER_ACTIVATED=1 ;;
          umber-finch-3) UMBER_RAN=1 ;;
        esac
      else
        printf '  %s: present but empty or unreadable\n' "$name"
      fi
    fi
  done
fi

if [[ -d "$LOG_DIR" ]]; then
  if /usr/bin/grep -a -R -F -q -- "[umber-finch] worker forked" "$LOG_DIR" 2>/dev/null; then
    UMBER_ACTIVATED=1
    printf '%s\n' "  logs: [umber-finch] worker forked"
  elif /usr/bin/grep -a -R -F -q -- "[umber-finch]" "$LOG_DIR" 2>/dev/null; then
    UMBER_STARTED=1
    printf '%s\n' "  logs: umber-finch mentioned (some lines are error-path only)"
  else
    printf '%s\n' "  logs: no umber-finch lines"
  fi
else
  printf '  logs folder not found: %s\n' "$(shorten "$LOG_DIR")"
fi

if [[ "$UMBER_RAN" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it ran"
  FOUND=1
elif [[ "$UMBER_ACTIVATED" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it was activated"
  FOUND=1
elif [[ "$UMBER_STARTED" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it started"
  FOUND=1
elif [[ "$UMBER_CODE" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: code present but never ran"
  FOUND=1
else
  printf '%s\n' "  RESULT: Not found"
fi
printf '%s\n' "  Source: https://github.com/LiteLoaderCC/claude-risk-control-report"
printf '%s\n' "  Source: https://github.com/LayoutXML/Umber-Finch-check"
printf '\n'

printf '%s\n' "GLISTENING SUMMIT"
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
    printf '%s\n' "  ion-dist.asar: cai_glistening_summit or SendBrowserReport present"
  else
    printf '%s\n' "  ion-dist.asar: Glistening Summit identifiers not found"
  fi
  if contains_file "$ION" "console_mellow_thicket" || contains_file "$ION" "verification_portal_dapper_pebble"; then
    printf '%s\n' "  related flags: console_mellow_thicket or verification_portal_dapper_pebble present"
    FOUND=1
  fi
  if contains_file "$ION" "js.hcaptcha.com" || contains_file "$ION" "browser_report"; then
    printf '%s\n' "  browser_report / hCaptcha markers: present (reported separately, not proof a report was sent)"
    FOUND=1
  fi
fi

if [[ "$DATA_READABLE" -eq 1 ]]; then
  LEVELDB="$DATA_DIR/Local Storage/leveldb"
  if [[ -d "$LEVELDB" ]]; then
    if /usr/bin/grep -a -R -F -q -- "cai_glistening_summit.next" "$LEVELDB" 2>/dev/null; then
      SUMMIT_STARTED=1
      printf '%s\n' "  local storage: cai_glistening_summit.next"
    fi
    if /usr/bin/grep -a -R -F -q -- "cai_glistening_summit.last" "$LEVELDB" 2>/dev/null; then
      SUMMIT_LAST=1
      printf '%s\n' "  local storage: cai_glistening_summit.last"
    fi
  fi
fi

if [[ "$SUMMIT_LAST" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it ran"
  FOUND=1
elif [[ "$SUMMIT_STARTED" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it started"
  FOUND=1
elif [[ "$SUMMIT_CODE" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: code present but never ran"
  FOUND=1
else
  printf '%s\n' "  RESULT: Not found"
fi
printf '%s\n' "  Source: https://github.com/LiteLoaderCC/claude-risk-control-report"
printf '\n'

printf '%s\n' "SIFT"
SIFT_CODE=0
SIFT_SCRIPT=0
SIFT_BEACONS=0
if [[ -n "$ION" ]]; then
  if contains_file "$ION" "siftBeaconKey" || contains_file "$ION" "siftCdnHost" || contains_file "$ION" "s-cdn.anthropic.com"; then
    SIFT_CODE=1
    printf '%s\n' "  ion-dist.asar: Sift configuration present"
  else
    printf '%s\n' "  ion-dist.asar: Sift configuration not found"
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
  fi
  while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    SIFT_BEACONS=$((SIFT_BEACONS + 1))
    date_line="$(/usr/bin/strings "$hit" | /usr/bin/grep -E -i '^date:' | /usr/bin/head -n 1 || true)"
    printf '  beacon file: %s %s\n' "$(shorten "$hit")" "$date_line"
    if [[ "$REVEAL_TITLES" -eq 1 ]]; then
      title_raw="$(/usr/bin/strings "$hit" | /usr/bin/grep -o 't=[^&[:space:]]*' | /usr/bin/head -n 1 || true)"
      if [[ -n "$title_raw" ]]; then
        encoded="${title_raw#t=}"
        decoded="$(printf '%s' "$encoded" | /usr/bin/perl -pe 's/\+/ /g; s/%([0-9A-Fa-f]{2})/chr hex $1/eg')"
        printf '    title: %s\n' "$decoded"
      fi
    fi
  done < <(/usr/bin/grep -a -R -l -F -- "s-cdn.anthropic.com/images/" "$dir" 2>/dev/null || true)
done

if [[ "$SIFT_BEACONS" -gt 0 ]]; then
  printf '  beacon count: %s\n' "$SIFT_BEACONS"
  if [[ "$REVEAL_TITLES" -eq 0 ]]; then
    printf '%s\n' "  titles hidden. Re-run with --reveal-titles to show decoded page titles locally."
  fi
elif [[ "$SIFT_SCRIPT" -eq 1 ]]; then
  printf '%s\n' "  Sift script cached, no image beacons retained"
fi

SSID=0
if [[ "$DATA_READABLE" -eq 1 ]]; then
  for db in "$DATA_DIR/Cookies" "$DATA_DIR/Network/Cookies"; do
    if [[ -f "$db" ]]; then
      count="$(/usr/bin/sqlite3 "file:${db}?mode=ro&immutable=1" "SELECT count(*) FROM cookies WHERE name='__ssid';" 2>/dev/null || true)"
      if [[ "$count" =~ ^[0-9]+$ && "$count" -gt 0 ]]; then
        SSID=1
        printf '%s\n' "  __ssid cookie: present (value hidden)"
      fi
    fi
  done
fi

if [[ "$SIFT_BEACONS" -gt 0 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it ran"
  FOUND=1
elif [[ "$SIFT_SCRIPT" -eq 1 || "$SSID" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: evidence it was activated"
  FOUND=1
elif [[ "$SIFT_CODE" -eq 1 ]]; then
  printf '%s\n' "  RESULT: Found: code present but never ran"
  FOUND=1
else
  printf '%s\n' "  RESULT: Not found"
fi
printf '%s\n' "  Source: https://github.com/DavidBellamy/claude-sift-beacon-evidence"
printf '%s\n' "  Source: https://github.com/LiteLoaderCC/claude-risk-control-report"
printf '\n'
printf '%s\n' "Finding nothing is not proof that nothing ran. Logs rotate and Claude clears its cache."
printf '%s\n' "Account IDs, cookie values, and fingerprint hashes are never printed."

if [[ "$INCOMPLETE" -eq 1 ]]; then
  exit 2
fi
if [[ "$APP_FOUND" -eq 0 && "$DATA_READABLE" -eq 0 ]]; then
  exit 3
fi
if [[ "$FOUND" -eq 1 ]]; then
  exit 1
fi
exit 0
