#!/usr/bin/env bash
# Takes the App Store screenshots: builds Swiss Alarm for the Simulator, runs it with sample data
# (-AlarmieScreenshots, see App/Services/ScreenshotDemo.swift) on an iPhone 6.9" and an iPad 13",
# and saves each tab to AppStore/screenshots/<device>/NN-name.png. Needs macOS with Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
out=AppStore/screenshots
bundle=com.nicklitvin.alarm
note=A1A1E000-0000-4000-8000-000000000001
rm -rf "$out"; mkdir -p "$out" build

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
  local id=$1 dir="$out/$2"
  mkdir -p "$dir"
  xcrun simctl boot "$id" 2>/dev/null || true
  xcrun simctl bootstatus "$id" -b
  xcrun simctl status_bar "$id" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
  xcrun simctl ui "$id" appearance light
  xcrun simctl install "$id" "$app"
  # Each screen is a fresh launch that starts on it (-AlarmieScreen): opening a link from
  # outside the app would show an "Open in Swiss Alarm?" prompt.
  # Now and then the Simulator shows a launch before it's drawn: a blank screen makes a tiny PNG
  # (under 150 KB; real ones are over 220 KB), so try again.
  snap() { # screen file
    local try
    for try in 1 2 3 4; do
      xcrun simctl terminate "$id" "$bundle" 2>/dev/null || true
      xcrun simctl launch "$id" "$bundle" -AlarmieScreenshots -AlarmieScreen "$1"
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
  snap alarms 01-alarms
  snap timers 02-timers
  snap todos 03-todos
  snap notes 04-notes
  snap "note/$note" 05-note
  snap calculator 06-calculator
  xcrun simctl ui "$id" appearance dark
  snap todos 07-todos-dark
  xcrun simctl ui "$id" appearance light
  xcrun simctl shutdown "$id" || true
}

shoot "$iphone" iphone
shoot "$ipad" ipad
ls -R "$out"
