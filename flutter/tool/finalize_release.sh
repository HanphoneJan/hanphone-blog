#!/usr/bin/env bash
# 校验并转正 CI 生成的 Flutter draft Release。
#
# 用法：
#   tool/finalize_release.sh                        # tag 默认 app-v<pubspec 版本>
#   tool/finalize_release.sh app-v1.1.4
#   tool/finalize_release.sh app-v1.1.4 --verify-only   # 只校验（已发布版本也可用）
#   tool/finalize_release.sh app-v1.1.4 --dry-run       # 校验后不转正
#
# 前置：
#   - tag 已推送，且 CI 已按该 tag 建好 draft Release（tag 推送或 workflow_dispatch 传 tag）
#   - Release 里有 manifest.json + SHA256SUMS-<版本>.txt 与全部安装包
#   - 已登录 gh（gh auth status）
#
# 校验内容：tag 与 pubspec 版本一致、12 个发布资产齐全（android 三 ABI、
# linux amd64/arm64 各 deb/rpm/AppImage、windows amd64 zip+setup、windows arm64 zip）、
# 每个资产的名称/大小/sha256 与 manifest 一致。通过后取消 draft（不设 Latest）。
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
VERIFY_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --notes) NOTES="${2:?--notes 需要文件路径}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --verify-only) VERIFY_ONLY=1; shift ;;
    -h|--help)
      sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    app-v*) TAG="$1"; shift ;;
    *) echo "未知参数：$1" >&2; exit 1 ;;
  esac
done

if ! git rev-parse --verify --quiet "refs/tags/$TAG" >/dev/null; then
  echo "tag $TAG 不存在；先创建并推送 tag" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Release: $REPO $TAG"
if ! gh api "repos/$REPO/releases/tags/$TAG" > "$TMP/release.json" 2>/dev/null; then
  # 草稿 Release 不走 /releases/tags（该接口对 draft 一律 404），
  # 退回列表接口按 tag 找：列表对已认证用户会带出草稿。
  gh api "repos/$REPO/releases?per_page=100" 2>/dev/null \
    | python3 -c '
import json, sys
tag = sys.argv[1]
items = [r for r in json.load(sys.stdin) if r.get("tag_name") == tag]
sys.stdout.write(json.dumps(items[0]) if items else "")
' "$TAG" > "$TMP/release.json" || true
  if [[ ! -s "$TMP/release.json" ]]; then
    echo "找不到 $TAG 的 Release：先跑 tag 触发的 CI（会生成 draft）" >&2
    exit 1
  fi
fi

python3 - "$TMP/release.json" "$TMP/meta" <<'PY'
import json
import sys

release = json.load(open(sys.argv[1], encoding='utf-8'))
manifest = [a for a in release.get('assets', []) if a.get('name') == 'manifest.json']
if not manifest:
    sys.exit('Release 里没有 manifest.json')
lines = [
    f"IS_DRAFT={'true' if release.get('draft') else 'false'}",
    f"MANIFEST_ID={manifest[0]['id']}",
]
open(sys.argv[2], 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
print(f"资产 {len(release.get('assets', []))} 个，draft={release.get('draft')}")
PY
# shellcheck disable=SC1090
source "$TMP/meta"

if [[ "$IS_DRAFT" != "true" && "$VERIFY_ONLY" -ne 1 ]]; then
  echo "Release 已经是发布状态；只校验请加 --verify-only，补包请先 workflow_dispatch（update_existing=true）" >&2
  exit 1
fi

gh api -H "Accept: application/octet-stream" \
  "repos/$REPO/releases/assets/$MANIFEST_ID" > "$TMP/manifest.json"

dart run tool/release_manifest.dart \
  --check-manifest "$TMP/manifest.json" \
  --tag "$TAG" \
  --version "$VERSION" \
  --require-release

python3 - "$TMP/release.json" "$TMP/manifest.json" <<'PY'
import json
import sys

release = json.load(open(sys.argv[1], encoding='utf-8'))
manifest = json.load(open(sys.argv[2], encoding='utf-8'))
assets = {a['name']: a for a in release.get('assets', [])}
problems = []
checked = 0
for art in manifest['artifacts']:
    name = art['name']
    asset = assets.get(name)
    if asset is None:
        problems.append(f'缺失 {name}')
        continue
    if asset.get('size') != art['size']:
        problems.append(f"{name} 大小 {asset.get('size')} != {art['size']}")
    digest = (asset.get('digest') or '').lower()
    want = 'sha256:' + art['sha256'].lower()
    if digest:
        checked += 1
        if digest != want:
            problems.append(f'{name} sha256 不匹配')
if problems:
    sys.exit('\n'.join(problems))
print(f'✓ manifest 与 Release 一致（{len(manifest["artifacts"])} 个资产，{checked} 个校验 sha256）')
PY

if [[ "$VERIFY_ONLY" -eq 1 ]]; then
  echo "✓ 校验通过（未改动 Release）"
  if [[ "$IS_DRAFT" != "true" ]]; then
    echo "校验 Release 索引…"
  else
    exit 0
  fi
elif [[ "$DRY_RUN" -eq 1 ]]; then
  echo "（--dry-run，不转正）"
  exit 0
else
  if [[ -n "$NOTES" ]]; then
    gh release edit "$TAG" --notes-file "$NOTES"
  fi
  gh release edit "$TAG" --draft=false --latest=false
  echo "✓ 已发布 https://github.com/$REPO/releases/tag/$TAG"
  echo "校验 Release 索引…"
fi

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
