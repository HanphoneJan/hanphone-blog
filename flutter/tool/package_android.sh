#!/usr/bin/env bash
# 按 CPU 架构拆分 Android release APK（参考 FlClash 的命名）。
# 产物：
#   build/package/hanphone-blog_<version>_android-armv8.apk
#   build/package/hanphone-blog_<version>_android-armv7.apk
#   build/package/hanphone-blog_<version>_android-amd64.apk
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(grep '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | cut -d+ -f1)"
OUT="$ROOT/build/package"
SRC="$ROOT/build/app/outputs/flutter-apk"
mkdir -p "$OUT"

flutter build apk --release --split-per-abi

cp "$SRC/app-arm64-v8a-release.apk" "$OUT/hanphone-blog_${VERSION}_android-armv8.apk"
cp "$SRC/app-armeabi-v7a-release.apk" "$OUT/hanphone-blog_${VERSION}_android-armv7.apk"
cp "$SRC/app-x86_64-release.apk" "$OUT/hanphone-blog_${VERSION}_android-amd64.apk"

ls -lh "$OUT/hanphone-blog_${VERSION}_android-armv8.apk" \
  "$OUT/hanphone-blog_${VERSION}_android-armv7.apk" \
  "$OUT/hanphone-blog_${VERSION}_android-amd64.apk"
