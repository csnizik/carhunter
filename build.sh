#!/bin/bash
# Builds Carhunter.app into dist/. Run on macOS with Xcode installed.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="dist/Carhunter.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Carhunter "$APP/Contents/MacOS/Carhunter"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Ad-hoc signature: enough for local notifications, Keychain, and login item.
codesign --force --sign - "$APP"

echo ""
echo "Built $APP"
echo "Install (required for launch-at-login to work):"
echo "  rm -rf /Applications/Carhunter.app && cp -R $APP /Applications/"
echo "  open /Applications/Carhunter.app"
