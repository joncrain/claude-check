#!/bin/zsh
# shellcheck shell=bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=Config/AppIdentity.sh
. "$ROOT/Config/AppIdentity.sh"

cat > "$ROOT/Sources/ClaudeCheck/AppIdentity.swift" <<EOF
enum AppIdentity {
    /// Generated from Config/AppIdentity.sh. Edit that file, then rebuild.
    static let displayName = "${APP_DISPLAY_NAME}"
    static let bundleName = "${APP_BUNDLE_NAME}"
    static let bundleIdentifier = "${APP_BUNDLE_IDENTIFIER}"
}
EOF
