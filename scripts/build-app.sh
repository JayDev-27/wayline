#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift build -c release
binary_directory="$(swift build -c release --show-bin-path)"
bundle="$PWD/build/Wayline.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"

install -m 755 "$binary_directory/Windowflight" "$bundle/Contents/MacOS/Wayline"
install -m 644 scripts/Info.plist "$bundle/Contents/Info.plist"
/usr/bin/ditto Sources/Windowflight/Resources "$bundle/Contents/Resources"
/usr/bin/codesign --force --sign - "$bundle"
printf '%s\n' "$bundle"
