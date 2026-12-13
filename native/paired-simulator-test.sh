#!/usr/bin/env bash
set -euo pipefail

read -r phone_runtime watch_runtime <<< "$(xcrun simctl list runtimes -j | python3 -c '
import json, sys

runtimes = [runtime["identifier"] for runtime in json.load(sys.stdin)["runtimes"] if runtime["isAvailable"]]

def versions(platform):
    marker = "." + platform + "-"
    return {tuple(map(int, name.split(marker)[1].split("-"))): name for name in runtimes if marker in name}

phones, watches = versions("iOS"), versions("watchOS")
for version in sorted(phones, reverse=True):
    compatible = [w for w in watches if w[0] == (11 if version[0] == 18 else version[0]) and w[1] <= version[1]]
    if compatible:
        print(phones[version], watches[max(compatible)])
        break
else:
    sys.exit("No matching iOS and watchOS simulator runtimes")
')"

phone="$(xcrun simctl create 'Caddie test iPhone' 'iPhone 16' "$phone_runtime")"
watch="$(xcrun simctl create 'Caddie test Watch' 'Apple Watch Series 10 (46mm)' "$watch_runtime")"

cleanup() {
    if [[ ${1:-0} != 0 ]]; then
        for device in "$phone" "$watch"; do
            xcrun simctl spawn "$device" log show --last 5m --style compact \
                --predicate 'subsystem == "com.caddie.pilot.connectivity"' 2>/dev/null || true
        done
    fi
    xcrun simctl delete "$watch" "$phone" >/dev/null 2>&1 || true
}
trap 'cleanup "$?"' EXIT

xcrun simctl pair "$watch" "$phone"
xcrun simctl bootstatus "$phone" -b
xcrun simctl bootstatus "$watch" -b
xcodebuild -project Caddie.xcodeproj -scheme CaddieWatch -configuration Debug \
  -destination "platform=watchOS Simulator,id=$watch" -derivedDataPath DerivedData \
  CODE_SIGNING_ALLOWED=NO build-for-testing
xcrun simctl install "$phone" DerivedData/Build/Products/Debug-iphonesimulator/Caddie.app
xcrun simctl install "$watch" DerivedData/Build/Products/Debug-watchsimulator/CaddieWatch.app
xcrun simctl launch "$phone" com.caddie.pilot
xcodebuild -project Caddie.xcodeproj -scheme CaddieWatch -configuration Debug \
  -destination "platform=watchOS Simulator,id=$watch" -derivedDataPath DerivedData \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test-without-building
