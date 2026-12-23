#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app="$root/build/App Uninstaller.app"

swift build -c release --package-path "$root"
bin="$(swift build -c release --package-path "$root" --show-bin-path)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/AppUninstaller" "$app/Contents/MacOS/AppUninstaller"
cp "$root/Support/Info.plist" "$app/Contents/Info.plist"
iconutil --convert icns --output "$app/Contents/Resources/AppIcon.icns" "$root/Support/AppIcon.iconset"

identity="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '!found && /Apple Development/ { print $2; found = 1 }')}"
if [ -z "$identity" ]; then
    echo "No Apple Development certificate found. macOS will ask for Full Disk Access again after this build." >&2
fi
codesign --force --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
plutil -lint "$app/Contents/Info.plist"

echo "$app"
