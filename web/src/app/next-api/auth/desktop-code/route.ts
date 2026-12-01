import { NextRequest, NextResponse } from 'next/server'
import { apiBase, forwardHeaders } from '@/lib/serverAuth'

export const runtime = 'nodejs'

/**
 * 网页登录态 → 桌面客户端 SSO（BFF）。
 *
 * 浏览器把当前 access token 放 Authorization；BFF 透传给博客后端
 * POST /auth/desktop-code，后端为桌面端创建独立会话并返回一次性 code。
 */
export async function POST(request: NextRequest) {
  const authorization = request.headers.get('authorization')
  if (!authorization) {
    return NextResponse.json({ flag: false, message: '请先在网页登录' }, { status: 401 })
  }

  try {
    const upstream = await fetch(`${apiBase()}/auth/desktop-code`, {
      method: 'POST',
      headers: forwardHeaders(request, { authorization }),
      // 设备名走 JSON body：HTTP 头只能是 latin-1，中文会直接让 fetch 抛
      // 「Cannot convert argument to a ByteString」，表现为 502。
      body: JSON.stringify({ deviceName: '桌面客户端' }),
      cache: 'no-store',
    })
    const data = await upstream.json()
    return NextResponse.json(data, { status: upstream.status })
  } catch {
    return NextResponse.json(
      { flag: false, message: '桌面登录服务暂不可用' },
      { status: 502 }
    )
  }
}
