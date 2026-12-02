#!/usr/bin/env bash
# 构建 Linux 可分发安装包：deb（默认）+ rpm（有 fpm 时）+ AppImage（有 linuxdeploy 时）。
#
# 产物命名与客户端更新规则一致：hanphone-blog_<版本>_linux-<arch>.<ext>
# 例如 hanphone-blog_1.1.3_linux-amd64.deb。
#
# 用法：
#   ./tool/package_linux.sh               # 先 flutter build linux --release
#   ./tool/package_linux.sh --skip-build  # CI 已构建过
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SKIP_BUILD=0
if [[ "${1:-}" == "--skip-build" ]]; then
  SKIP_BUILD=1
fi

VERSION="$(grep '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | cut -d+ -f1)"
ARCH="$(dpkg --print-architecture)"
case "$(uname -m)" in
  x86_64|amd64) FLUTTER_ARCH="x64"; RPM_ARCH="x86_64"; PKG_ARCH="amd64" ;;
  aarch64|arm64) FLUTTER_ARCH="arm64"; RPM_ARCH="aarch64"; PKG_ARCH="arm64" ;;
  *) echo "不支持的架构: $(uname -m)" >&2; exit 1 ;;
esac
BUNDLE="$ROOT/build/linux/$FLUTTER_ARCH/release/bundle"
OUT_DIR="$ROOT/build/package"
PKG="$OUT_DIR/linux-deb"

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  flutter build linux --release
fi

if [[ ! -x "$BUNDLE/hanphone_blog" ]]; then
  echo "找不到 $BUNDLE/hanphone_blog，先执行 flutter build linux --release" >&2
  exit 1
fi

rm -rf "$PKG"
mkdir -p \
  "$PKG/DEBIAN" \
  "$PKG/usr/lib/hanphone-blog" \
  "$PKG/usr/bin" \
  "$PKG/usr/share/applications" \
  "$PKG/usr/share/icons/hicolor/512x512/apps"

cp -a "$BUNDLE/." "$PKG/usr/lib/hanphone-blog/"

cat > "$PKG/usr/bin/hanphone-blog" <<'WRAPPER'
#!/bin/sh
# Flutter/GTK 在 Wayland 会话下可能只创建进程、不出窗口（本机实测）；
# 默认走 XWayland，需要试 Wayland 时显式 GDK_BACKEND=wayland。
export GDK_BACKEND="${GDK_BACKEND:-x11}"
exec /usr/lib/hanphone-blog/hanphone_blog "$@"
WRAPPER
chmod 0755 "$PKG/usr/bin/hanphone-blog"

cp "$ROOT/../web/public/icon-512x512.png" \
  "$PKG/usr/share/icons/hicolor/512x512/apps/cn.hanphone.blog.app.png"

cat > "$PKG/usr/share/applications/cn.hanphone.blog.app.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=云林有风
Comment=云林有风多端客户端
Exec=hanphone-blog %u
Icon=cn.hanphone.blog.app
Terminal=false
Categories=Network;News;
MimeType=x-scheme-handler/hanphone;
StartupWMClass=cn.hanphone.hanphone_blog
DESKTOP

cat > "$PKG/DEBIAN/control" <<CONTROL
Package: hanphone-blog
Version: $VERSION
Section: net
Priority: optional
Architecture: $ARCH
Maintainer: Hanphone <hanphone@hanphone.cn>
Depends: libgtk-3-0, libsecret-1-0, libmpv2
Description: 云林有风博客多端客户端
 Linux / Windows / macOS / Android / iOS 一套代码的博客客户端。
CONTROL

mkdir -p "$OUT_DIR"
DEB="$OUT_DIR/hanphone-blog_${VERSION}_linux-${PKG_ARCH}.deb"
dpkg-deb --root-owner-group --build "$PKG" "$DEB"
echo "deb: $DEB"

# RPM 可选：需要 fpm + rpm 命令（CI 安装）。依赖名按 Fedora/RHEL 命名。
if command -v fpm >/dev/null 2>&1 && command -v rpm >/dev/null 2>&1; then
  RPM="$OUT_DIR/hanphone-blog_${VERSION}_linux-${PKG_ARCH}.rpm"
  fpm -s dir -t rpm \
    -n hanphone-blog -v "$VERSION" -a "$RPM_ARCH" \
    --rpm-summary "云林有风博客多端客户端" \
    --description "云林有风博客多端客户端（Linux 桌面版）" \
    --url "https://hanphone.cn" --license "MIT" --vendor "Hanphone" \
    --depends gtk3 --depends libsecret --depends mpv-libs \
    -C "$PKG" --prefix / -p "$RPM" usr
  echo "rpm: $RPM"
else
  echo "提示：未找到 fpm/rpm，跳过 RPM；CI 会安装后产出 .rpm。"
fi

# AppImage 可选：需要 linuxdeploy 在 PATH 中。
if command -v linuxdeploy >/dev/null 2>&1; then
  APP_DIR="$OUT_DIR/AppDir"
  rm -rf "$APP_DIR"
  mkdir -p "$APP_DIR/usr/bin"
  # 整个 bundle 放进 usr/bin，保证 flutter 的 data/ 与可执行文件同目录。
  cp -a "$BUNDLE/." "$APP_DIR/usr/bin/"
  cp "$ROOT/../web/public/icon-512x512.png" "$APP_DIR/hanphone-blog.png"
  cat > "$APP_DIR/hanphone-blog.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=云林有风
Comment=云林有风多端客户端
Exec=hanphone_blog %u
Icon=hanphone-blog
Terminal=false
Categories=Network;News;
MimeType=x-scheme-handler/hanphone;
DESKTOP
  ( cd "$OUT_DIR" && linuxdeploy \
      --appdir "$APP_DIR" \
      --desktop-file "$APP_DIR/hanphone-blog.desktop" \
      --icon-file "$APP_DIR/hanphone-blog.png" \
      --output appimage )
  APPIMAGE="$(ls -t "$OUT_DIR"/*.AppImage 2>/dev/null | head -1 || true)"
  if [[ -n "$APPIMAGE" ]]; then
    mv "$APPIMAGE" "$OUT_DIR/hanphone-blog_${VERSION}_linux-${PKG_ARCH}.AppImage"
    echo "AppImage: $OUT_DIR/hanphone-blog_${VERSION}_linux-${PKG_ARCH}.AppImage"
  fi
else
  echo "提示：未找到 linuxdeploy，跳过 AppImage；只产出 deb。"
fi
