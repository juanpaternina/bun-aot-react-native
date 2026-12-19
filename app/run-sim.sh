#!/bin/bash
# With a booted simulator: builds Bun and the app in Release, installs it and prints the BENCH lines.
set -e
cd "$(dirname "$0")/ios"
Bun/build-bun.sh sim
xcodebuild -workspace BunApp.xcworkspace -scheme BunApp -configuration Release -sdk iphonesimulator -arch arm64 \
  -derivedDataPath dd CODE_SIGNING_ALLOWED=NO build > build.log 2>&1 || { grep error: build.log | head; exit 1; }
xcrun simctl install booted dd/Build/Products/Release-iphonesimulator/BunApp.app
xcrun simctl launch --console-pty --terminate-running-process booted com.example.BunApp 2>&1 | grep --line-buffered BENCH
