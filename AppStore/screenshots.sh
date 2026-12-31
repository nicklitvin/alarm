#!/usr/bin/env bash
# Takes the App Store screenshots: builds Skip Alarm for the Simulator, runs it with sample data
# (-AlarmieScreenshots, see App/Services/ScreenshotDemo.swift) on an iPhone 6.9" and an iPad 13",
# then puts each one under its caption (AppStore/frame.py) in AppStore/screenshots/<device>/NN-name.png.
# The plain ones stay in build/raw. Needs macOS with Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
out=AppStore/screenshots
raw=build/raw
bundle=com.nicklitvin.alarm
note=A1A1E000-0000-4000-8000-000000000001
rm -rf "$out" "$raw"; mkdir -p "$out" "$raw"

[ -f Config/Signing.local.xcconfig ] || printf 'DEVELOPMENT_TEAM =\nAPP_BUNDLE_ID = %s\n' "$bundle" > Config/Signing.local.xcconfig
[ -d Alarm.xcodeproj ] || xcodegen generate

# The first available simulator whose name matches, newest runtime first.
device() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
want = sys.argv[1:]
runtimes = json.load(sys.stdin)["devices"]
for name in want:
    for runtime in sorted(runtimes, reverse=True):
        if "iOS" not in runtime: continue
        for d in runtimes[runtime]:
            if d["name"].startswith(name): print(d["udid"]); sys.exit(0)
sys.exit(1)' "$@"
}

iphone=$(device "iPhone 17 Pro Max" "iPhone 16 Pro Max" "iPhone 16 Plus")
ipad=$(device "iPad Pro 13-inch" "iPad Pro (12.9-inch)")
echo "iPhone: $iphone  iPad: $ipad"

xcodebuild build -project Alarm.xcodeproj -scheme Alarm -configuration Release \
  -destination "id=$iphone" -derivedDataPath build/screens \
  CODE_SIGNING_ALLOWED=NO \
  2>&1 | tee build/screens.log | grep -E 'error:|BUILD (SUCCEEDED|FAILED)' || true
grep -q 'BUILD SUCCEEDED' build/screens.log || { tail -n 60 build/screens.log; exit 1; }
app=$(find build/screens/Build/Products/Release-iphonesimulator -maxdepth 1 -name '*.app' | head -n 1)

shoot() { # device-id folder
  local id=$1 dir="$raw/$2"
  mkdir -p "$dir"
  xcrun simctl boot "$id" 2>/dev/null || true
  xcrun simctl bootstatus "$id" -b
  # The iPad's status bar says AM or PM, so its evening shots need a full date.
  clock() { xcrun simctl status_bar "$id" override --time "$1" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100; }
  clock "9:41"
  if [ "$2" = ipad ]; then
    # Which spelling simctl takes differs between Xcode versions; "9:41" (AM) stays if none works.
    local day time; day=$(date +%Y-%m-%d)
    for time in "${day}T21:41:00.000$(date +%z | sed 's/..$/:&/')" "${day}T21:41:00.000Z" "${day}T21:41:00Z" "9:41 PM"; do
      clock "$time" 2>/dev/null && { echo "iPad evening clock: $time"; break; }
    done
  fi
  xcrun simctl ui "$id" appearance light
  xcrun simctl install "$id" "$app"
  # Each screen is a fresh launch that starts on it (-AlarmieScreen): opening a link from
  # outside the app would show an "Open in Skip Alarm?" prompt.
  # Now and then the Simulator shows a launch before it's drawn: a blank screen makes a tiny PNG
  # (under 150 KB; real ones are over 220 KB), so try again.
  # `evening` makes it 9:41 PM for the app (its time zone, for this launch only), so the 6:45 AM
  # alarm is 9 hours away and can be skipped; otherwise it's 9:41 AM, like the status bar.
  snap() { # screen file morning|evening [launch argument]
    local try want=581 utc offset sign=+ zone
    [ "$3" = evening ] && want=1301
    for try in 1 2 3 4; do
      utc=$((10#$(date -u +%H) * 60 + 10#$(date -u +%M)))
      offset=$(((want - utc + 2160) % 1440 - 720))
      sign=+; [ "$offset" -lt 0 ] && { sign=-; offset=$((-offset)); }
      # Only for this launch, never exported: a Simulator booted with it keeps it for every app.
      zone=$(printf 'GMT%s%02d%02d' "$sign" $((offset / 60)) $((offset % 60)))
      # Closing it first in a separate step sometimes closed the new launch, and the Home Screen was photographed.
      SIMCTL_CHILD_TZ=$zone xcrun simctl launch --terminate-running-process "$id" "$bundle" -AlarmieScreenshots -AlarmieScreen "$1" ${4:+"$4"}
      sleep $((10 + try * 4))
      xcrun simctl io "$id" screenshot "$dir/$2.png"
      [ "$(stat -f %z "$dir/$2.png")" -gt 150000 ] && return 0
      echo "$2 came out blank, trying again"
    done
    echo "::error::$2 is still blank after 4 tries"
    return 1
  }
  # A first launch after installing is slow: let it settle before the real shots.
  xcrun simctl launch "$id" "$bundle" -AlarmieScreenshots
  sleep 20
  snap alarms 01-skip evening
  xcrun simctl ui "$id" appearance dark
  snap alarms 02-skipped evening -AlarmieSkipNext
  xcrun simctl ui "$id" appearance light
  clock "9:41"
  snap timers 03-timers morning
  snap todos 04-todos morning
  snap "note/$note" 05-note morning
  snap calculator 06-calculator morning
  xcrun simctl shutdown "$id" || true
}

shoot "$iphone" iphone
shoot "$ipad" ipad

python3 -m venv build/venv
build/venv/bin/pip install --quiet pillow
build/venv/bin/python AppStore/frame.py "$raw" "$out"
# The same pictures with the other languages' captions, in AppStore/screenshots/<language>/<device>.
npm install --no-save --prefix build/pw playwright-core
node AppStore/localize.mjs
ls -R "$out"
