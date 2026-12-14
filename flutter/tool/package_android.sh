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

# 证书必须与正式 release keystore 一致（2026-12 起不再用 debug key 签正式包），
# 否则装过旧版本的设备升级时报「签名冲突」，App Links 指纹也对不上。
# keystore 由 HANPHONE_KEYSTORE 指向，CI 里从 Secret 还原；本机在 ~/.hanphone-keys/。
EXPECTED_CERT="a8b9fec93a27b50af4d323560da55345ea742d4df9de6f2cb8be8a47dcd43c37"
SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
APKSIGNER="$(ls -1 "$SDK_DIR"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1 || true)"
if [[ -z "$APKSIGNER" ]]; then
  echo "找不到 apksigner（ANDROID_HOME=$SDK_DIR），无法校验签名" >&2
  exit 1
fi
for apk in "$OUT/hanphone-blog_${VERSION}_android-armv8.apk" \
           "$OUT/hanphone-blog_${VERSION}_android-armv7.apk" \
           "$OUT/hanphone-blog_${VERSION}_android-amd64.apk"; do
  # APK 是 v2/v3 签名，keytool -printcert -jarfile 会报「不是已签名的 jar」，必须用 apksigner
  info="$("$APKSIGNER" verify --print-certs "$apk" 2>/dev/null || true)"
  # 输出格式随 build-tools 版本变（旧版 "Signer #1 certificate SHA-256 digest: ..."，
  # 新版 "V2 Signer: certificate SHA-256 digest: ..."），只认 "SHA-256 digest:" 之后的串
  digests="$(printf '%s\n' "$info" | sed -n 's/.*SHA-256 digest: //p' | tr -d ' ')"
  cert="${digests%%$'\n'*}"
  cert="${cert//:/}"
  cert="${cert,,}"
  if [[ "$cert" != "$EXPECTED_CERT" ]]; then
    echo "签名证书不对：$(basename "$apk") -> ${cert:-未知}" >&2
    echo "期望 $EXPECTED_CERT；这样发出去安装会报「已安装了签名冲突的应用」。" >&2
    exit 1
  fi
done
echo "✓ 三架构 APK 签名与固定证书一致"

ls -lh "$OUT/hanphone-blog_${VERSION}_android-armv8.apk" \
  "$OUT/hanphone-blog_${VERSION}_android-armv7.apk" \
  "$OUT/hanphone-blog_${VERSION}_android-amd64.apk"
