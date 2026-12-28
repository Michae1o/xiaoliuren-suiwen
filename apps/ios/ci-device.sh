#!/usr/bin/env bash
# 主仓与加密备用任务共用的原生真机入口。只在 CI 的独立工作区中执行。
set -euo pipefail
cd "$(dirname "$0")"
revision=${1:?expected commit}
[[ "$revision" =~ ^[0-9a-f]{40}$ ]]
bundle=cn.guatai.xiaoliuren.ios
test -f iosApp/iOSApp.swift
test -f iosApp/Judge/JudgeEngine.swift
test -f iosApp/Judge/QuickRead.swift
test -f iosApp/Views/XLRRealtimeFog.swift
shared_ui=iosApp/Views/SharedUI
test -f "$shared_ui/FogShader.metal"
test -f "$shared_ui/RecallAmbient.metal"
test -z "$(find "$shared_ui" -type f ! -name '*.swift' ! -name '*.metal' -print)"
test -z "$(find iosApp ReadingShared ReadingWidget -type f \( -name '*.kt' -o -name '*.m' -o -name '*.mm' -o -name '*.h' \) -print)"
ditto ../android/kuikly/androidApp/src/main/assets Assets
xcodegen generate
plist=iosApp/Info.plist
buddy=/usr/libexec/PlistBuddy
for key in XLR_SOURCE_REVISION; do
    "$buddy" -c "Delete :$key" "$plist" 2>/dev/null || true
done
"$buddy" -c "Add :string $variant" "$plist"
"$buddy" -c "Add :XLR_SOURCE_REVISION string $revision" "$plist"
build_device() {
  xcodebuild -project iosApp.xcodeproj -scheme iosApp -configuration Release -sdk iphoneos \
    -destination 'generic/platform=iOS' -derivedDataPath build-ipa \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    PROVISIONING_PROFILE_SPECIFIER="" SUIWEN_PRODUCT_BUNDLE_IDENTIFIER="$bundle" build
}

# Xcode 26 按需挂载 Metal 工具链。部分托管 Mac 首次挂载失败，编译器本身无法启动。
# 只在缺失工具链时修复一次。Swift 或着色器源码报错直接保留原始失败状态。
mkdir -p build-ipa
build_device 2>&1 | tee build-ipa/device-attempt.log || {
  status=$?
  grep -Fq "cannot execute tool 'metal' due to missing Metal Toolchain" build-ipa/device-attempt.log || exit "$status"
  echo '修复 Xcode Metal 工具链后重试一次'
  xcodebuild -downloadComponent MetalToolchain
  build_device
}
app=build-ipa/Build/Products/Release-iphoneos/iosApp.app
test -s "$app/iosApp"
test -s "$app/default.metallib"
widget="$app/PlugIns/ReadingWidget.appex"
test -s "$widget/ReadingWidget"
for key in CFBundleVersion CFBundleShortVersionString; do
    test "$("$buddy" -c "Print :$key" "$widget/Info.plist")" = "$("$buddy" -c "Print :$key" "$plist")"
done
test "$("$buddy" -c "Print :CFBundleIdentifier" "$widget/Info.plist")" = "$bundle.ReadingWidget"
for key in CFBundleVersion CFBundleShortVersionString XLR_SOURCE_REVISION; do
    test "$("$buddy" -c "Print :$key" "$app/Info.plist")" = "$("$buddy" -c "Print :$key" "$plist")"
done
test "$("$buddy" -c "Print :CFBundleIdentifier" "$app/Info.plist")" = "$bundle"
mkdir Payload
cp -R "$app" Payload/
zip -qry "iosApp-unsigned.ipa" Payload
