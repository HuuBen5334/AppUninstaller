#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root/build/App Uninstaller.app"

swift build -c release --package-path "$root"
bin="$(swift build -c release --package-path "$root" --show-bin-path)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$bin/AppUninstaller" "$app/Contents/MacOS/AppUninstaller"
cp "$root/Support/Info.plist" "$app/Contents/Info.plist"

codesign --force --sign - "$app"
codesign --verify --strict "$app"
plutil -lint "$app/Contents/Info.plist"

echo "$app"
