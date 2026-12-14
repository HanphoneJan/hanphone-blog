import { NextRequest, NextResponse } from 'next/server'
import { apiBase, forwardHeaders, setRefreshCookie } from '@/lib/serverAuth'

export const runtime = 'nodejs'

/**
 * OAuth 登录后补建会话。
 *
 * 回调 URL 里只带一枚 2 分钟、一次性的 code（不带 access token）：页面把 code 交给这里，
 * BFF 服务端去后端兑换成「access + refresh」，refresh 写进 HttpOnly Cookie，
 * access 只回给页面放进 localStorage。这样 URL、历史记录、Referer 里都没有长期凭证。
 */
export async function POST(request: NextRequest) {
  const body = await request.json().catch(() => null)
  const code = (body?.code as string | undefined) || request.nextUrl.searchParams.get('code') || ''
  if (!code) {
    return NextResponse.json({ flag: false, message: '缺少登录凭证' }, { status: 400 })
  }

  try {
    const upstream = await fetch(`${apiBase()}/oauth/app/exchange`, {
      method: 'POST',
      headers: forwardHeaders(request, { 'content-type': 'application/json' }),
      body: JSON.stringify({ code }),
      cache: 'no-store',
    })
    const data = await upstream.json()
    if (!data?.flag || !data?.data?.refreshToken) {
      return NextResponse.json(
        { flag: false, message: data?.message || '建立会话失败' },
        { status: 401 }
      )
    }
    const res = NextResponse.json({
      flag: true,
      data: { token: data.data.token, expire: data.data.expire },
    })
    setRefreshCookie(res, data.data.refreshToken)
    return res
  } catch {
    return NextResponse.json({ flag: false, message: '服务暂不可用' }, { status: 502 })
  }
}
