#!/usr/bin/env bash
#
# 一次性轮换「站点共享 JWT 密钥」。
#
# 为什么需要脚本：同一枚密钥被四个服务共用，任何一个漏改都会造成「改了却没人能登录」
# 或者「改了但漏洞还在」（2026-12 安全评估 C-00 的根因，以及照片墙那次漏改风险）。
#
#   后端            server/.env              TOKEN_SECRET
#   文件服务        admin-file/.env          SECRET_KEY
#   聊天服务        chat-server/.env         JWT_SECRET
#   照片墙          photo-wall-server/.env   SECRET_KEY（+ SESSION_SECRET）
#
# 用法（务必先停流量/低峰执行）：
#   scripts/rotate-jwt.sh --dry-run        # 只打印将改哪些文件，不动盘
#   scripts/rotate-jwt.sh                  # 真改，权限降到 600
#
# 改完还要做两件事，顺序不能反（脚本会把命令再打印一遍）：
#   1. 重启四个服务；
#   2. 吊销全部会话（轮换之后再吊销，否则持旧密钥的人可以再 adopt 一次种会话）。
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=1
fi

if ! command -v openssl >/dev/null 2>&1; then
  echo "缺少 openssl，无法生成密钥" >&2
  exit 1
fi

NEW_SECRET="$(openssl rand -base64 48 | tr -d '\n')"
NEW_SESSION_SECRET="$(openssl rand -base64 32 | tr -d '\n')"

# set_key <file> <KEY> <value>
set_key() {
  local file="$1" key="$2" value="$3"
  if [ ! -f "$file" ]; then
    echo "  [跳过] $file 不存在（该服务不在本机部署目录下？）"
    return 1
  fi
  if grep -q "^${key}=" "$file"; then
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "  [dry-run] $file: 替换 ${key}=(已隐藏)"
    else
      # 用 | 作分隔符：base64 可能含 / 与 +
      sed -i "s|^${key}=.*|${key}=${value}|" "$file"
      chmod 600 "$file"
      echo "  [ok] $file: ${key} 已更新，权限 600"
    fi
  else
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "  [dry-run] $file: 追加 ${key}=(已隐藏)"
    else
      printf '%s=%s\n' "$key" "$value" >>"$file"
      chmod 600 "$file"
      echo "  [ok] $file: 追加 ${key}，权限 600"
    fi
  fi
}

echo "== 1/2 轮换共享 JWT 密钥 =="
set_key "$ROOT/server/.env" TOKEN_SECRET "$NEW_SECRET" || true
set_key "$ROOT/admin-file/.env" SECRET_KEY "$NEW_SECRET" || true
set_key "$ROOT/chat-server/.env" JWT_SECRET "$NEW_SECRET" || true
set_key "$ROOT/photo-wall-server/.env" SECRET_KEY "$NEW_SECRET" || true

echo
echo "== 2/2 照片墙 session 密钥（原默认值是 123456） =="
set_key "$ROOT/photo-wall-server/.env" SESSION_SECRET "$NEW_SESSION_SECRET" || true

echo
cat <<'EOF'
下一步（顺序不能反）：

  1) 重启四个服务：
       sudo systemctl restart blog
       pm2 restart hanphone-chat-server
       pm2 restart atlas            # 照片墙 node 进程名以本机 pm2 ls 为准
       pm2 restart hanphone-file    # 文件名以本机 pm2 ls 为准

  2) 吊销全部 refresh 会话（密钥里不含 refresh，光换密钥杀不掉已建立的会话）：
       psql -h <PG_HOST> -U <PG_USERNAME> -d blog -c \
         "UPDATE t_user_session SET revoked_at = now(), revoked_reason = 'SEC_KEY_ROTATION' WHERE revoked_at IS NULL;"

  3) 验收：
       curl -s -H "token: <旧伪造令牌>" https://hanphone.cn/api/admin/getBlogCount   # 必须 401
       curl -s -o /dev/null -w '%{http_code}\n' https://hanphone.cn/nodejs/atlas/Admin/getAdminTag  # 必须 401

  4) 全站用户需重新登录一次（这是硬轮换的代价，公告一下）。
EOF
