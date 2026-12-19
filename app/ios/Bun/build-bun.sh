#!/bin/bash
# build-bun.sh sim|device : Metro bundle -> AoT -> libaot.dylib + bridge.dylib in out/<sdk>/
set -e
cd "$(dirname "$0")"
if [ "$1" = sim ]; then SDK=iphonesimulator; PLAT=7; MIN=-mios-simulator-version-min=17.0; else SDK=iphoneos; PLAT=2; MIN=-miphoneos-version-min=17.0; fi
(cd ../.. && npx react-native bundle --platform ios --dev false --minify false --entry-file index.js --bundle-output ios/Bun/main.jsbundle.js >/dev/null)
"${BUN:-$HOME/.bun/bin/bun}" trim.ts ./app-rn.js app-rn-exe  # removes what is unused: 68 -> 44 MB
mkdir -p out/$SDK
python3 -I ../../../lib/to-dylib.py app-rn-exe out/$SDK/libaot.dylib $PLAT
xcrun --sdk $SDK clang -arch arm64 $MIN -O2 -Inode-api -shared -undefined dynamic_lookup bridge.c -o out/$SDK/bridge.dylib
