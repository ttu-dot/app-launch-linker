#!/bin/bash
set -euo pipefail
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p build
c++ -std=c++17 tests/core.cpp -o build/core
build/core
compile() {
  clang++ -std=c++17 -fobjc-arc -framework ApplicationServices -framework AppKit -framework Foundation -framework ServiceManagement -framework UniformTypeIdentifiers "$@"
}
bundle() {
  local dir="build/$1.app/Contents"
  mkdir -p "$dir/MacOS" "$dir/Resources"
  cat > "$dir/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.ttu-dot.$2</string>
<key>CFBundleName</key><string>$1</string>
<key>CFBundleExecutable</key><string>Launcher</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.0</string>
<key>CFBundleVersion</key><string>8</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleIconFile</key><string>Link.icns</string>
</dict></plist>
PLIST
  shift 2
  compile "$@" -o "$dir/MacOS/Launcher"
  if test -f build/Link.icns; then cp build/Link.icns "$dir/Resources/"; fi
  cp LICENSE "$dir/Resources/"
  codesign -s - --force "${dir%/Contents}"
  codesign --verify --strict "${dir%/Contents}"
}
if test -f Icon.mm; then
  compile Icon.mm -o build/icon
  mkdir -p build/Link.iconset
  build/icon
  iconutil -c icns build/Link.iconset
fi
bundle "App Launch Linker" AppLaunchLinker -arch arm64 -arch x86_64 -O2 Linker.mm
archs=$(lipo -archs "build/App Launch Linker.app/Contents/MacOS/Launcher")
echo "$archs"
[[ "$archs" == *arm64* && "$archs" == *x86_64* ]]
if test -f tests/e2e.mm; then
  for f in WorkA Target Other; do bundle "$f" "$f" tests/fixture.mm; done
  bundle "WorkB 2027" WorkB tests/fixture.mm
  bundle "图像 Studio" WorkC tests/fixture.mm
  for n in {1..20}; do
    dir="build/Work$n.app"
    cp -R build/WorkA.app "$dir"
    if [[ "$n" == 10 ]]; then
      cp "$dir/Contents/MacOS/Launcher" "$dir/Contents/MacOS/Launcher-bin"
      cp "$dir/Contents/MacOS/Launcher" "$dir/Contents/MacOS/Helper"
    fi
    plutil -replace CFBundleIdentifier -string "io.github.ttu-dot.Work$n" "$dir/Contents/Info.plist"
    codesign -s - --force "$dir"
  done
  bundle Layout Layout tests/layout.mm
  build/Layout.app/Contents/MacOS/Launcher &
  layout_pid=$!
  ( sleep 18; if kill -0 "$layout_pid" 2>/dev/null; then sample "$layout_pid" 1 -file build/layout-sample.txt && head -100 build/layout-sample.txt; fi ) &
  monitor_pid=$!
  wait "$layout_pid"
  wait "$monitor_pid"
  build/Layout.app/Contents/MacOS/Launcher reopen
  bundle Harness Harness tests/e2e.mm
  build/Harness.app/Contents/MacOS/Launcher 2>build/test.log || { cat build/test.log; exit 1; }
  cat build/test.log
  bundle ScreenFixture ScreenFixture tests/screen.mm
  build/ScreenFixture.app/Contents/MacOS/Launcher
fi
cd build
ditto -c -k --keepParent "App Launch Linker.app" App-Launch-Linker.zip
shasum -a 256 App-Launch-Linker.zip > SHA256SUMS
