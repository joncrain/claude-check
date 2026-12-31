#!/bin/zsh
# shellcheck shell=bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# shellcheck source=Config/AppIdentity.sh
. "$ROOT/Config/AppIdentity.sh"
"$ROOT/Scripts/sync-identity.sh"

# Explicit minimum macOS version for both slices.
DEPLOY_TARGET="13.0"
export MACOSX_DEPLOYMENT_TARGET="$DEPLOY_TARGET"

swift build -c release --triple "arm64-apple-macosx${DEPLOY_TARGET}" --product ClaudeCheck
ARM_BIN="$ROOT/.build/out/Products/Release/ClaudeCheck"
ARM_COPY="$ROOT/.build/ClaudeCheck-arm64"
cp "$ARM_BIN" "$ARM_COPY"

swift build -c release --triple "x86_64-apple-macosx${DEPLOY_TARGET}" --product ClaudeCheck
X86_BIN="$ROOT/.build/out/Products/Release/ClaudeCheck"
X86_COPY="$ROOT/.build/ClaudeCheck-x86_64"
cp "$X86_BIN" "$X86_COPY"

APP="$ROOT/${APP_BUNDLE_NAME}.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$ARM_COPY" "$X86_COPY" -output "$APP/Contents/MacOS/${APP_BUNDLE_NAME}"
chmod +x "$APP/Contents/MacOS/${APP_BUNDLE_NAME}"
/usr/bin/swift "$ROOT/Scripts/make-icon.swift" "$APP/Contents/Resources/AppIcon.icns"

/usr/bin/plutil -create xml1 "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleDevelopmentRegion -string "en" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleExecutable -string "$APP_BUNDLE_NAME" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleIdentifier -string "$APP_BUNDLE_IDENTIFIER" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleInfoDictionaryVersion -string "6.0" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleName -string "$APP_DISPLAY_NAME" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleDisplayName -string "$APP_DISPLAY_NAME" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundlePackageType -string "APPL" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleShortVersionString -string "1.0.0" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleVersion -string "1" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert LSMinimumSystemVersion -string "$DEPLOY_TARGET" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert NSHighResolutionCapable -bool YES "$APP/Contents/Info.plist"
/usr/bin/plutil -insert NSPrincipalClass -string "NSApplication" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert LSApplicationCategoryType -string "public.app-category.utilities" "$APP/Contents/Info.plist"
/usr/bin/plutil -insert CFBundleIconFile -string "AppIcon" "$APP/Contents/Info.plist"

# Ad-hoc sign so Gatekeeper on this Mac can launch the local build.
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Architectures: $(lipo -archs "$APP/Contents/MacOS/${APP_BUNDLE_NAME}")"
echo "Minimum macOS: $DEPLOY_TARGET"
echo "Ad-hoc signed. Developer ID signing and notarization are documented in README.md."
