#!/usr/bin/env bash
#
# 新机器 / 新环境检查 release 签名材料（**只校验，绝不生成新密钥**）。
#
# 换机器时最容易犯的错是「没有 keystore 就重新生成一把」—— 那等于换了个 App 身份，
# 所有装过旧版的设备都会报「签名冲突」，App Links 也立刻失效。
# 正确做法是把同一份 keystore 复制过去（见 AGENTS.md「Android 正式签名」）。
#
# 用法：
#   scripts/setup-signing.sh                      # 默认读 ~/.hanphone-keys/
#   HANPHONE_KEYSTORE=/path/to/hanphone-release.jks \
#   HANPHONE_KEYSTORE_PASSWORD=xxx scripts/setup-signing.sh
#
# 校验通过时会把本机 release 构建需要的环境变量打印出来。
set -uo pipefail

EXPECTED="a8b9fec93a27b50af4d323560da55345ea742d4df9de6f2cb8be8a47dcd43c37"
HOME_KEYS="$HOME/.hanphone-keys"
KEYSTORE="${HANPHONE_KEYSTORE:-$HOME_KEYS/hanphone-release.jks}"
ALIAS="${HANPHONE_KEY_ALIAS:-hanphone}"

if [ ! -f "$KEYSTORE" ]; then
  cat >&2 <<EOF
[FAIL] 找不到 keystore：$KEYSTORE

不要重新生成！从离线加密备份恢复同一份文件：

  # 恢复（在一台你信任的机器上，口令从密码管理器里取）
  gpg -d hanphone-release.jks.gpg > ~/.hanphone-keys/hanphone-release.jks
  chmod 600 ~/.hanphone-keys/hanphone-release.jks

  # 口令
  printf '%s' '<口令>' > ~/.hanphone-keys/password.txt && chmod 600 ~/.hanphone-keys/password.txt

然后重跑本脚本。
EOF
  exit 1
fi

PASSWORD="${HANPHONE_KEYSTORE_PASSWORD:-}"
if [ -z "$PASSWORD" ] && [ -f "$HOME_KEYS/password.txt" ]; then
  PASSWORD="$(tr -d '\n' < "$HOME_KEYS/password.txt")"
fi
if [ -z "$PASSWORD" ]; then
  echo "[FAIL] 缺少口令：设置 HANPHONE_KEYSTORE_PASSWORD，或放到 $HOME_KEYS/password.txt" >&2
  exit 1
fi

if ! command -v keytool >/dev/null 2>&1; then
  echo "[FAIL] 找不到 keytool（装一个 JDK，Android 构建本来也需要）" >&2
  exit 1
fi

INFO="$(keytool -list -v -keystore "$KEYSTORE" -alias "$ALIAS" -storepass "$PASSWORD" 2>/dev/null)"
if [ -z "$INFO" ]; then
  echo "[FAIL] 读不出证书：口令或别名（$ALIAS）不对？" >&2
  exit 1
fi

ACTUAL="$(printf '%s\n' "$INFO" | awk -F'SHA256: ' '/SHA256:/{print $2; exit}' | tr -d ':' | tr 'A-F' 'a-f' | tr -d '[:space:]')"
if [ -z "$ACTUAL" ]; then
  echo "[FAIL] 读不出证书指纹：口令或别名（$ALIAS）不对，或文件损坏" >&2
  exit 1
fi

if [ "$ACTUAL" != "$EXPECTED" ]; then
  cat >&2 <<EOF
[FAIL] 证书指纹不一致：这不是正式签名那把 key。
  实际：$ACTUAL
  期望：$EXPECTED

用它出的包无法覆盖安装现有版本，assetlinks 也不会认。请换成正式 keystore。
EOF
  exit 1
fi

echo "[OK] 签名材料正确：$KEYSTORE（alias=$ALIAS，SHA-256=${ACTUAL:0:8}…）"
echo
echo "本机 release 构建可以直接跑："
echo "  cd android && ./gradlew :app:assembleRelease"
echo "  cd flutter && flutter build apk --release"
echo
echo "或显式传入（CI / 多环境脚本里用）："
echo "  export HANPHONE_KEYSTORE=\"$KEYSTORE\""
echo "  export HANPHONE_KEY_ALIAS=\"$ALIAS\""
echo "  export HANPHONE_KEYSTORE_PASSWORD='<口令>'"
echo "  export HANPHONE_KEY_PASSWORD='<口令>'"
