#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
node generate-data.mjs --check
swiftc -frontend -parse -swift-version 5 -target arm64-apple-ios15.0 \
  iosApp/*.swift iosApp/Core/*.swift iosApp/Views/*.swift iosApp/Views/SharedUI/*.swift iosApp/Judge/*.swift \
  ReadingShared/*.swift ReadingWidget/*.swift
swiftc -swift-version 5 -typecheck iosApp/Judge/*.swift
if [[ ${1:-} == --parity ]]; then
    : "${KOTLINX_DATETIME_JAR:?set the kotlinx-datetime-jvm 0.6.2 JAR path}"
    work=$(mktemp -d "${TMPDIR:-/tmp}/suiwen-parity.XXXXXXXX")
    trap 'rm -f -- "$work/compare" "$work/reference.jar"; rmdir "$work"' EXIT
    kotlin=../android/kuikly/shared/src/commonMain/kotlin/com/xlr/k/judge
    kotlinc -classpath "$KOTLINX_DATETIME_JAR" "$kotlin"/*.kt Tests/Reference.kt -d "$work/reference.jar"
    swiftc -swift-version 5 -O iosApp/Judge/*.swift Tests/Compare.swift -o "$work/compare"
    kotlin -classpath "$work/reference.jar:$KOTLINX_DATETIME_JAR" com.xlr.k.judge.ReferenceKt | TZ=UTC "$work/compare"
fi
