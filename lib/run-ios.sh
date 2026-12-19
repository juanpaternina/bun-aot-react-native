#!/bin/bash
# A plain SwiftUI app that loads Bun AoT as a library. Usage: ./run-ios.sh sim | device [runs]
set -e
cd "$(dirname "$0")"
MODE=${1:-sim}; N=${2:-1}
H=$(dirname "$(find ~/Library/Caches/node-gyp -name node_api.h | head -1)")
if [ $MODE = sim ]; then SDK=iphonesimulator; PLAT=7; MIN=-mios-simulator-version-min=17.0; else SDK=iphoneos; PLAT=2; MIN=-miphoneos-version-min=17.0; fi
mkdir -p out/$SDK
python3 -I to-dylib.py ${EXE:-app-exe} out/$SDK/libaot.dylib $PLAT >/dev/null
xcrun --sdk $SDK clang -arch arm64 $MIN -O2 -I"$H" -shared -undefined dynamic_lookup bridge.c -o out/$SDK/bridge.dylib
cp host.c ios/App/host.c
(cd ios && xcodegen -q && xcodebuild -project AotLib.xcodeproj -scheme AotLib -configuration Release -sdk $SDK -arch arm64 -derivedDataPath ../out/dd -allowProvisioningUpdates $([ $MODE = sim ] && echo CODE_SIGNING_ALLOWED=NO) build 2>&1 | grep -E 'error:|BUILD' || true)
APP=out/dd/Build/Products/Release-$SDK/AotLib.app
mkdir -p $APP/Frameworks && cp out/$SDK/libaot.dylib out/$SDK/bridge.dylib $APP/Frameworks/
[ $MODE = device ] && [ -f ../jsi-test/jsi-ios.dylib ] && cp ../jsi-test/jsi-ios.dylib $APP/Frameworks/jsi.dylib
if [ $MODE = sim ]; then
  codesign -f -s - $APP/Frameworks/*.dylib $APP 2>/dev/null
  SIM=$(xcrun simctl create aotlib-probe "iPhone 16" | tail -1); xcrun simctl boot $SIM; xcrun simctl bootstatus $SIM >/dev/null
  xcrun simctl install $SIM $APP
  for i in $(seq $N); do xcrun simctl launch --console-pty --terminate-running-process $SIM com.example.AotLib -bench 2>&1; done
  xcrun simctl shutdown $SIM; xcrun simctl delete $SIM
else
  ID=$(codesign -dvvv $APP 2>&1 | grep -m1 '^Authority=' | cut -d= -f2-)
  codesign -d --entitlements out/ent.plist --xml $APP 2>/dev/null
  codesign -f -s "$ID" $APP/Frameworks/*.dylib 2>/dev/null; codesign -f -s "$ID" --entitlements out/ent.plist $APP 2>/dev/null
  DEV=${DEV:?set DEV to the iPhone UDID}
  xcrun devicectl device install app --device $DEV $APP >/dev/null
  for i in $(seq $N); do echo "-- launch $i"; timeout 60 xcrun devicectl device process launch --device $DEV --console --terminate-existing com.example.AotLib -- -bench 2>&1 | grep -E 'BENCH|JS->|error|dyld|signal|exit code' || true; done
fi
