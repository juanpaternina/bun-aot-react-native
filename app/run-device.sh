#!/bin/bash
# iPhone: builds in Release, installs and launches, alternating Bun AoT and Hermes. Usage: ./run-device.sh [runs]
cd "$(dirname "$0")/ios"
: "${DEV:?set DEV to the iPhone UDID: xcrun devicectl list devices}" "${TEAM:?set TEAM to your Apple team}"
Bun/build-bun.sh device >../bun-build.log 2>&1 || { tail ../bun-build.log; exit 1; }
xcodebuild -workspace BunApp.xcworkspace -scheme BunApp -configuration Release -destination "id=$DEV" -derivedDataPath dd-device -allowProvisioningUpdates DEVELOPMENT_TEAM=$TEAM build > build-device.log 2>&1 || { grep error: build-device.log | head; exit 1; }
xcrun devicectl device install app --device $DEV dd-device/Build/Products/Release-iphoneos/BunApp.app >/dev/null || exit 1
: > ../device.log
for i in $(seq ${1:-5}); do
  if [ $((i % 2)) = 1 ]; then order='bun hermes'; else order='hermes bun'; fi
  for e in $order; do
    flag=; [ $e = hermes ] && flag=-hermes
    echo "== $e $i" >> ../device.log
    timeout 11 xcrun devicectl device process launch --device $DEV --console --terminate-existing com.example.BunApp -- $flag >> ../device.log 2>&1
    sleep 2
  done
done
