#!/bin/bash
# 单独复制到临时构建目录，避免污染现有 Xcode 工程或替换 Assets。
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d "$PWD/build-preview.XXXXXX")"
echo "模拟器验证目录 $out"
ditto iosApp "$out/iosApp"
ditto ReadingShared "$out/ReadingShared"
ditto ReadingWidget "$out/ReadingWidget"
ditto Tests/UI "$out/Tests/UI"
ditto ../android/kuikly/androidApp/src/main/assets "$out/Assets"
cp project.yml project-simulator.yml "$out/"
cd "$out"
xcodegen generate --spec project-simulator.yml
runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json,sys
rows=[r for r in json.load(sys.stdin)["runtimes"] if ".iOS-" in r["identifier"] and r["isAvailable"]]
print(max(rows,key=lambda r:tuple(map(int,r["version"].split("."))))["identifier"])')
model="com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro"
if [[ $# -gt 0 ]]; then model="$1"; fi
device=$(xcrun simctl create "Suiwen-Port-$$" "$model" "$runtime")
function close_test_device() {
    xcrun simctl shutdown "$device" || true
    xcrun simctl delete "$device"
}
trap close_test_device EXIT
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl status_bar "$device" override --time "09:41" --batteryState charged --batteryLevel 100
result=0
xcodebuild test -project iosApp.xcodeproj -scheme PortFlow -configuration Debug \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
    -parallel-testing-enabled NO -resultBundlePath PortFlow.xcresult || result=$?
if [[ -d PortFlow.xcresult ]]; then
    xcrun xcresulttool export attachments --path PortFlow.xcresult --output-path Screenshots
fi
exit "$result"
