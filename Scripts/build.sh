#!/bin/bash
# Produces a locally launchable, ad-hoc signed app. No developer credentials needed.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Penrose
out=Penrose.app/Contents
mkdir -p "$out/MacOS" "$out/Resources"
install -m 755 .build/release/Penrose "$out/MacOS/Penrose"
install -m 644 Resources/Penrose.icns "$out/Resources/"
install -m 644 Resources/Info.plist "$out/Info.plist"
plutil -lint "$out/Info.plist"
codesign --force --sign - Penrose.app
codesign --verify --deep --strict --verbose=2 Penrose.app
echo "Ready: $PWD/Penrose.app"
