#!/usr/bin/env bash
set -euo pipefail

phone_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
watch_sdk="$(xcrun --sdk watchsimulator --show-sdk-version)"
phone_runtime="com.apple.CoreSimulator.SimRuntime.iOS-${phone_sdk//./-}"
watch_runtime="com.apple.CoreSimulator.SimRuntime.watchOS-${watch_sdk//./-}"
phone_app="DerivedData/Build/Products/Debug-iphonesimulator/Caddie.app"
watch_app="$phone_app/PlugIns/CaddieWatch.app"
test "$(plutil -extract WKCompanionAppBundleIdentifier raw "$watch_app/Info.plist")" = \
    "$(plutil -extract CFBundleIdentifier raw "$phone_app/Info.plist")"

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
xcrun simctl install "$phone" "$phone_app"
xcrun simctl install "$watch" "$watch_app"
xcrun simctl launch "$phone" com.caddie.pilot
xcodebuild -project Caddie.xcodeproj -scheme CaddieWatch -configuration Debug \
  -destination "platform=watchOS Simulator,id=$watch" -derivedDataPath DerivedData \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test-without-building
