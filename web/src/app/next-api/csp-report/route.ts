import { NextRequest, NextResponse } from 'next/server'

export const runtime = 'nodejs'

/**
 * CSP 违规上报端点（`/admin` 的严格策略目前是 Report-Only）。
 *
 * 浏览器会把被拦下的资源、指令、页面写进这里；先只记日志，观察期结束后
 * 再决定要不要把 `/admin` 的 `Content-Security-Policy-Report-Only`
 * 升级成 `Content-Security-Policy`（见 `web/middleware.ts`）。
 */
export async function POST(request: NextRequest) {
  try {
    const body = await request.text()
    // 只截前 2000 字符，避免被大量上报刷爆日志
    console.warn('[csp-report]', body.slice(0, 2000))
  } catch {
    // 上报失败不影响用户，静默
  }
  return new NextResponse(null, { status: 204 })
}
