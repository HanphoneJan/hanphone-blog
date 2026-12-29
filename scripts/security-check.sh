#!/usr/bin/env bash
#
# 安全基线验收（只读）。部署完新版本后跑一遍，确认这次修复真的生效。
#
#   scripts/security-check.sh                         # 打生产
#   BASE=https://staging.example.com scripts/security-check.sh
#   OLD_TOKEN='<渗透报告里那枚伪造令牌>' scripts/security-check.sh   # 额外验证旧令牌已失效
#   scripts/security-check.sh --active                # 额外做 6 次失败登录，确认第 6 次被限流
#
# 默认全部是 GET / 空 body POST 的只读探测，不写业务数据。
#
set -uo pipefail

BASE="${BASE:-https://hanphone.cn}"
FILE_BASE="${FILE_BASE:-https://file.hanphone.cn}"
UA="hanphone-security-check/$(date +%Y%m%d)"
ACTIVE=0
[ "${1:-}" = "--active" ] && ACTIVE=1

PASS=0
FAIL=0

code() { # code <method> <url> [extra curl args...]
  local method="$1" url="$2"; shift 2
  curl -s -o /dev/null -w '%{http_code}' -X "$method" -A "$UA" "$@" "$url"
}

ok()   { PASS=$((PASS+1)); printf '  \033[32mPASS\033[0m  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  \033[31mFAIL\033[0m  %s（实际：%s）\n' "$1" "$2"; }
note() { printf '\n== %s ==\n' "$1"; }

expect() { # expect <expected> <actual> <desc>
  if [ "$1" = "$2" ]; then ok "$3"; else bad "$3" "HTTP $2，期望 $1"; fi
}

note "1. 管理员接口不可越权"
expect 401 "$(code GET "$BASE/nodejs/atlas/admin/getAdminTag")"        "照片墙 /admin/* 无 token 401"
expect 401 "$(code GET "$BASE/nodejs/atlas/Admin/getAdminTag")"        "照片墙 /Admin/* 大小写变体 401（C-01）"
expect 401 "$(code POST "$BASE/nodejs/atlas/ADMIN/deleteUser" -H 'Content-Type: application/json' -d '{}')" \
       "照片墙 /ADMIN/deleteUser 401（C-01）"
expect 401 "$(code POST "$BASE/nodejs/atlas/upload" -H 'Content-Type: application/json' -d '{}')" \
       "照片墙匿名上传 401（M-06）"
ADMIN_ANON="$(code GET "$BASE/api/admin/getBlogCount")"
if [ "$ADMIN_ANON" = "200" ]; then bad "后台接口无 token 竟然 200" "HTTP $ADMIN_ANON"; else ok "后台接口无 token 被拒（HTTP $ADMIN_ANON）"; fi

note "2. 生产不暴露接口清单"
expect 404 "$(code GET "$BASE/api/v3/api-docs")"                       "Swagger 文档 prod 关闭（L-01）"
expect 404 "$(code GET "$BASE/api/swagger-ui/index.html")"             "Swagger UI prod 关闭（L-01）"
expect 404 "$(code GET "$BASE/api/actuator/env")"                      "Actuator env 不可达"
expect 404 "$(code GET "$BASE/api/actuator/heapdump")"                 "Actuator heapdump 不可达"

note "3. 判题服务不回显版本"
JUDGE_HEALTH="$(curl -s -A "$UA" "$BASE/judge-api/v1/health" || true)"
if printf '%s' "$JUDGE_HEALTH" | grep -qE '"(python|queue|sandbox)"'; then
  bad "health 仍回显版本/队列细节（I-01）" "见响应体"
else
  ok "health 只回 ok（I-01）"
fi

note "4. 文件域安全响应头（L-02）"
FILE_HEADERS="$(curl -sI -A "$UA" "$FILE_BASE/" || true)"
for h in "x-content-type-options: nosniff" "strict-transport-security" "x-frame-options"; do
  if printf '%s' "$FILE_HEADERS" | tr 'A-Z' 'a-z' | grep -qi "$h"; then ok "文件域含 $h"; else bad "文件域缺 $h" "无该响应头"; fi
done

note "5. 评论接口不回传邮箱（M-01）"
BLOG_ID="${BLOG_ID:-130}"
COMMENTS="$(curl -s -A "$UA" "$BASE/api/comments/$BLOG_ID" || true)"
if printf '%s' "$COMMENTS" | grep -q '"email"'; then
  bad "评论响应仍含 email 字段（M-01）" "需要重新构建部署后端"
else
  ok "评论响应不含 email 字段（M-01）"
fi

if [ -n "${OLD_TOKEN:-}" ]; then
  note "6. 渗透报告里的伪造令牌必须失效（C-00）"
  OLD_CODE="$(code GET "$BASE/api/admin/getBlogCount" -H "token: $OLD_TOKEN")"
  if [ "$OLD_CODE" = "200" ]; then
    bad "旧伪造令牌仍可访问后台！" "HTTP 200"
  else
    ok "旧伪造令牌已失效（HTTP $OLD_CODE）"
  fi
fi

if [ "$ACTIVE" = "1" ]; then
  note "7. 登录限流（M-02：10 次/分钟/IP，第 11 次应 429；每次换用户名以只触发 IP 维度）"
  LAST=""
  for i in $(seq 1 11); do
    LAST="$(code POST "$BASE/api/login" -H 'Content-Type: application/json' \
      -d "{\"username\":\"sec_probe_$i\",\"password\":\"wrong-password\"}")"
  done
  if [ "$LAST" = "429" ]; then ok "第 11 次失败登录被限流"; else bad "登录限流未生效" "第 11 次 HTTP $LAST"; fi
fi

printf '\n合计：%d 通过，%d 失败\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
