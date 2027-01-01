#!/bin/bash
# Runs the simulator build for real: cold start, service worker, deep link, and the app lock.
# `smoke.sh boot` only starts a simulator, which takes minutes, so the build can run meanwhile.
set -euo pipefail
ID=ai.amirsbck.fella
mkdir -p shots

if [ "${1:-}" = boot ]; then
  xcrun simctl list devices available -j | python3 -c '
import json, sys
found = [d["udid"] for r, l in json.load(sys.stdin)["devices"].items() if "iOS" in r for d in l if d["name"].startswith("iPhone")]
print(found[-1])' > shots/device.txt
  xcrun simctl boot "$(cat shots/device.txt)"
  exit
fi

DEVICE=$(cat shots/device.txt)
xcrun simctl bootstatus "$DEVICE" -b >/dev/null
xcrun simctl install "$DEVICE" xtool/Fella.app
failed=0

fail() { echo "::error::$1"; failed=1; }
shot() { xcrun simctl io "$DEVICE" screenshot "shots/$1.png" >/dev/null 2>&1 || fail "No screenshot: $1"; }
# A crashed app can stay listed, but without a process number.
alive() {
  local jobs
  jobs=$(xcrun simctl spawn "$DEVICE" launchctl list)
  if awk -v id="$ID" '$1 ~ /^[0-9]+$/ && index($3, id) { ok = 1 } END { exit !ok }' <<<"$jobs"; then
    echo "running after $1"
  else
    fail "Fella is not running after: $1"
  fi
}

xcrun simctl launch "$DEVICE" "$ID"
DATA=$(xcrun simctl get_app_container "$DEVICE" "$ID" data)
worker=no
for _ in $(seq 20); do
  sleep 2
  # This event name appears only in the service worker's own file, never in the page.
  if grep -rqa "pushsubscriptionchange" "$DATA/Library" 2>/dev/null; then worker=yes; break; fi
done
echo "service worker registered: $worker"
[ "$worker" = yes ] || fail "The service worker did not register"
sleep 3
shot 1-start
alive "cold start"

xcrun simctl terminate "$DEVICE" "$ID" || true
xcrun simctl openurl "$DEVICE" "fella://ios-settings"
sleep 8
shot 2-deep-link
alive "deep link"

xcrun simctl terminate "$DEVICE" "$ID" || true
xcrun simctl spawn "$DEVICE" notifyutil -s com.apple.BiometricKit.enrollmentChanged 1
xcrun simctl spawn "$DEVICE" notifyutil -p com.apple.BiometricKit.enrollmentChanged
xcrun simctl spawn "$DEVICE" defaults write "$ID" fella.faceIDLock -bool true
xcrun simctl launch "$DEVICE" "$ID"
sleep 8
shot 3-locked
alive "locked start"
xcrun simctl spawn "$DEVICE" notifyutil -p com.apple.BiometricKit_Sim.pearl.match
sleep 5
shot 4-after-face
alive "unlock"

exit $failed
