#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/GopsMacIsland.app
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp Veylit-LICENSE.txt "$app/Contents/Resources/"
cache="$PWD/build/modules-$(pwd -P | cksum | cut -d ' ' -f1)"
cp tools/Island.icns "$app/Contents/Resources/Island.icns"
cp Info.plist "$app/Contents/"
swiftc -module-cache-path "$cache" -target arm64-apple-macos14.0 *.swift -o "$app/Contents/MacOS/GopsMacIsland"
codesign --force -s - --entitlements sandbox.plist "$app"
codesign --verify --strict "$app"
