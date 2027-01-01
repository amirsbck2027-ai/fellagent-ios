#!/bin/bash
# Runs the simulator build for real: cold start, service worker, deep link, and the app lock.
set -euo pipefail
ID=ai.amirsbck.fella
mkdir -p shots

DEVICE=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
found = [d["udid"] for r, l in json.load(sys.stdin)["devices"].items() if "iOS" in r for d in l if d["name"].startswith("iPhone")]
print(found[-1])')
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b >/dev/null
xcrun simctl install "$DEVICE" xtool/Fella.app

alive() { xcrun simctl spawn "$DEVICE" launchctl list | grep -q "$ID" || { echo "::error::Fella is not running after: $1"; exit 1; }; }
shot() { xcrun simctl io "$DEVICE" screenshot "shots/$1.png" >/dev/null 2>&1; }

xcrun simctl launch "$DEVICE" "$ID"
DATA=$(xcrun simctl get_app_container "$DEVICE" "$ID" data)
worker=no
for _ in $(seq 20); do
  sleep 2
  if grep -rqa "sw.js" "$DATA/Library" 2>/dev/null; then worker=yes; break; fi
done
sleep 3
shot 1-start
alive "cold start"
echo "service worker registered: $worker"
[ "$worker" = yes ] || { find "$DATA/Library" | head -60; echo "::error::The service worker did not register"; exit 1; }

xcrun simctl terminate "$DEVICE" "$ID"
xcrun simctl openurl "$DEVICE" "fella://ios-settings"
sleep 6
shot 2-deep-link
alive "deep link"

xcrun simctl terminate "$DEVICE" "$ID" || true
xcrun simctl spawn "$DEVICE" notifyutil -s com.apple.BiometricKit.enrollmentChanged 1
xcrun simctl spawn "$DEVICE" notifyutil -p com.apple.BiometricKit.enrollmentChanged
xcrun simctl spawn "$DEVICE" defaults write "$ID" fella.faceIDLock -bool true
xcrun simctl launch "$DEVICE" "$ID"
sleep 6
shot 3-locked
alive "locked start"
xcrun simctl spawn "$DEVICE" notifyutil -p com.apple.BiometricKit_Sim.pearl.match
sleep 4
shot 4-after-face
alive "unlock"
