#!/bin/bash
set -euo pipefail
clang++ -fobjc-arc -framework AppKit -framework Foundation tests/smoke.mm -o build/smoke
cd "$1"
shasum -a 256 -c SHA256SUMS
ditto -x -k App-Launch-Linker.zip .
app="$PWD/App Launch Linker.app"
codesign --verify --deep --strict "$app"
plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"
archs=$(lipo -archs "$app/Contents/MacOS/Launcher")
echo "$archs"
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
../build/smoke "$app"
