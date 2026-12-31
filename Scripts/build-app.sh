#!/bin/zsh
# shellcheck shell=bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release --product ClaudeCheck

BIN="$ROOT/.build/release/ClaudeCheck"
APP="$ROOT/ClaudeCheck.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClaudeCheck"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
chmod +x "$APP/Contents/MacOS/ClaudeCheck"

# Ad-hoc sign so Gatekeeper on this Mac can launch the local build.
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Ad-hoc signed. Developer ID signing and notarization are documented in README.md."
