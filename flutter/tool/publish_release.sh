#!/usr/bin/env bash
# 发布 Flutter 版本：生成清单 → 上传 GitHub Release → 校验索引。
#
# 用法：
#   tool/publish_release.sh                     # tag 默认 app-v<pubspec 版本>
#   tool/publish_release.sh app-v1.1.3 --notes /tmp/opencode/release-1.1.3.md
#
# 前置：
#   - 产物已收集到 build/package（CI artifact 解压或本地打包）
#   - tag 已存在（tag 指向独立提交，不要和原生 v* 共用 commit）
#   - 已登录 gh（gh auth status）
#
# 发布后若 Release 列表/API 为空，按 AGENTS.md「Release 索引」处理：
# 网页逐个 Edit release → 原样 Update release（API PATCH 无效）。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

REPO="${RELEASE_REPO:-HanphoneJan/hanphone-blog}"
VERSION="$(grep '^version:' pubspec.yaml | sed 's/^version:[[:space:]]*//' | cut -d+ -f1)"
TAG="app-v${VERSION}"
NOTES=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --notes) NOTES="${2:?--notes 需要文件路径}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help)
      sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    app-v*) TAG="$1"; shift ;;
    *) echo "未知参数：$1" >&2; exit 1 ;;
  esac
done

PKG="$ROOT/build/package"
if [[ ! -d "$PKG" ]]; then
  echo "找不到 $PKG，先把各平台产物收集进来" >&2
  exit 1
fi
if ! git rev-parse --verify --quiet "refs/tags/$TAG" >/dev/null; then
  echo "tag $TAG 不存在；先创建并推送 tag，且不要和原生 v* 共用 commit" >&2
  exit 1
fi

if [[ ! -f "$PKG/manifest.json" || ! -f "$PKG/SHA256SUMS-${VERSION}.txt" ]]; then
  echo "生成 manifest.json + SHA256SUMS-${VERSION}.txt"
  dart run tool/release_manifest.dart --tag "$TAG" --strict
fi

mapfile -t FILES < <(
  find "$PKG" -maxdepth 1 -type f \
    \( -name '*.apk' -o -name '*.deb' -o -name '*.rpm' -o -name '*.AppImage' \
       -o -name '*.zip' -o -name '*.exe' -o -name '*.dmg' \
       -o -name 'manifest.json' -o -name 'SHA256SUMS-*.txt' \) | sort
)
if [[ ${#FILES[@]} -eq 0 ]]; then
  echo "$PKG 里没有可发布的资产" >&2
  exit 1
fi

# armv8 排在最前：1.1.3 及更早的客户端只认 arm64，遇到 armv8 命名会退回
# “第一个 .apk”，这样它们在 arm64 设备上仍能拿到正确的包。
ORDERED=()
for file in "${FILES[@]}"; do [[ "$file" == *_android-armv8.apk ]] && ORDERED+=("$file"); done
for file in "${FILES[@]}"; do [[ "$file" == *_android-armv8.apk ]] || ORDERED+=("$file"); done
FILES=("${ORDERED[@]}")

echo "tag: $TAG"
printf '  %s\n' "${FILES[@]##*/}"

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "（--dry-run，不上传）"
  exit 0
fi

if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  echo "Release 已存在，追加/覆盖资产"
  gh release upload "$TAG" "${FILES[@]}" --clobber --repo "$REPO"
else
  if [[ -z "$NOTES" ]]; then
    echo "首次创建 Release 需要 --notes <文件>" >&2
    exit 1
  fi
  gh release create "$TAG" "${FILES[@]}" \
    --repo "$REPO" \
    --title "Flutter ${TAG#app-v}" \
    --notes-file "$NOTES"
fi

# Flutter Release 不设 Latest，Latest 留给原生 v*
LATEST="$(gh api "repos/$REPO/releases/latest" --jq '.tag_name' 2>/dev/null || true)"
if [[ "$LATEST" == "$TAG" ]]; then
  echo "⚠ $TAG 被设成了 Latest；把原生版本设回 Latest：gh release edit <原生 tag> --latest=true" >&2
fi

echo "校验 Release 索引…"
sleep 5
if gh api "repos/$REPO/releases?per_page=100" --jq '.[].tag_name' | grep -qx "$TAG"; then
  echo "✓ $TAG 已出现在 Release 列表/API"
else
  cat >&2 <<EOF
⚠ $TAG 未出现在 Release 列表/API（直接 tag URL 仍然可访问）。
  这是 GitHub 批量删除 Release 后的索引失步，不是发布失败。
  修复：在浏览器逐个打开以下地址 → Edit release → 原样 Update release：
    https://github.com/$REPO/releases/edit/$TAG
  若仍为空，带 release id 找 GitHub Support 要求 reindex：
    gh api repos/$REPO/releases/tags/$TAG --jq '.id'
EOF
  exit 2
fi
