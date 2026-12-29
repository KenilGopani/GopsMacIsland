#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
app=build/GopsMacIsland.app
"$app/Contents/MacOS/GopsMacIsland" --self-test
swiftc -module-cache-path "$PWD/build/modules-$(pwd -P | cksum | cut -d ' ' -f1)" tools/Install.swift -o build/install-local
build/install-local
