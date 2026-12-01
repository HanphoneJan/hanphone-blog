#!/usr/bin/env bash
# 在 Linux 桌面注册 hanphone:// 自定义 scheme（第三方登录回跳）。
#
# 开发期使用：先 flutter build linux --release，再执行本脚本；
# 正式包在 M3 的打包流程里只需带上同一份 .desktop 文件。
set -euo pipefail

APP_NAME="云林有风"
APP_ID="cn.hanphone.blog.app"
SCHEME="hanphone"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="${1:-$ROOT/build/linux/x64/release/bundle/hanphone_blog}"

if [[ ! -x "$BIN" ]]; then
  echo "找不到可执行文件：$BIN" >&2
  echo "先执行：flutter build linux --release" >&2
  exit 1
fi

mkdir -p "$HOME/.config"
DESKTOP_DIR="$HOME/.local/share/applications"
DESKTOP_FILE="$DESKTOP_DIR/$APP_ID.desktop"
mkdir -p "$DESKTOP_DIR"

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=$APP_NAME
Comment=云林有风多端客户端
Exec=env GDK_BACKEND=x11 $BIN %u
Terminal=false
Categories=Network;News;
MimeType=x-scheme-handler/$SCHEME;
StartupWMClass=cn.hanphone.hanphone_blog
EOF

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$DESKTOP_DIR" || true
fi
if command -v xdg-mime >/dev/null 2>&1; then
  xdg-mime default "$APP_ID.desktop" "x-scheme-handler/$SCHEME"
fi

echo "已注册 $SCHEME:// → $DESKTOP_FILE"
echo "验证：xdg-mime query default x-scheme-handler/$SCHEME"
