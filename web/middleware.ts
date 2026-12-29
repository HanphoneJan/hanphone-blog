import { NextResponse } from 'next/server'
import type { NextRequest } from 'next/server'

/**
 * 域名架构说明：
 * - 主域名 (PRIMARY_DOMAIN): 博客应用（当前 Next.js 项目，由独立的 Nginx 配置代理）
 * - 文件域名 (FILE_DOMAIN): 文件服务（独立服务，运行在 4000 端口，由独立 Nginx 配置代理）
 *
 * 重定向逻辑说明：
 * - 此 middleware 仅处理到达博客应用的请求
 * - 文件域名的请求由其独立的 Nginx 配置直接代理到文件服务，不会到达此应用
 * - 因此重定向逻辑不会影响文件服务域名的正常工作
 * - 重定向仅在生产环境生效，且排除 localhost 和 127.0.0.1
 */

import { DOMAIN_CONFIG, PRIMARY_DOMAIN } from '@/lib/config'

export function middleware(request: NextRequest) {
  const url = request.nextUrl
  const hostname = request.headers.get('host') || ''

  // 0. 仅开发环境的骨架实验室，生产直接返回 404（避免流式 notFound 先发出 200 状态）
  if (
    process.env.NODE_ENV === 'production' &&
    (url.pathname === '/dev/skeleton-lab' || url.pathname.startsWith('/dev/skeleton-lab/'))
  ) {
    return new NextResponse('Not Found', { status: 404 })
  }

  // 1. 301重定向：非www域名重定向到www域名
  // 只在生产环境且不是localhost时执行
  // 注意：file.hanphone.cn 的请求不会到达此 middleware，因为由独立 Nginx 配置处理
  if (
    process.env.NODE_ENV === 'production' &&
    hostname !== PRIMARY_DOMAIN &&
    !hostname.startsWith('localhost') &&
    !hostname.startsWith('127.0.0.1')
  ) {
    const newUrl = new URL(url.pathname + url.search, `https://${PRIMARY_DOMAIN}`)
    return NextResponse.redirect(newUrl, 301)
  }

  // 2. 从Cookie获取主题设置（服务器端可访问）
  const themeCookie = request.cookies.get('theme')?.value
  const isDark = themeCookie === 'dark'

  // 3. 获取系统主题偏好（仅服务器端模拟，实际以客户端为准）
  const userAgent = request.headers.get('user-agent') || ''
  const prefersDark = userAgent.includes('Dark Mode')

  // 4. 决定最终主题（Cookie优先，否则使用系统偏好）
  const shouldBeDark = themeCookie ? isDark : prefersDark

  // 5. 克隆响应并添加主题类名到HTML
  const response = NextResponse.next()
  response.headers.set('x-theme', shouldBeDark ? 'dark' : 'light')

  // 6. 添加安全相关headers
  response.headers.set('X-Content-Type-Options', 'nosniff')
  response.headers.set('X-Frame-Options', 'DENY')
  response.headers.set('X-XSS-Protection', '1; mode=block')

  // 7. CSP（2026-12 安全评估：主站此前没有 CSP）
  //
  // 分两层，避免为了「严格」把 ISR 全改成动态渲染：
  //   a) 全站只上「零风险子集」——不含 default-src/script-src，不会影响现有内联脚本；
  //   b) 管理端 /admin 本是动态页，额外上带 nonce 的严格策略，但先走 Report-Only：
  //      观察期确认没有正常脚本被拦后，把 header 名换成 Content-Security-Policy 正式拦截。
  response.headers.set(
    'Content-Security-Policy',
    [
      "frame-ancestors 'none'",
      "base-uri 'self'",
      "form-action 'self'",
      "object-src 'none'",
    ].join('; '),
  )

  if (url.pathname.startsWith('/admin')) {
    const nonce = crypto.randomUUID().replace(/-/g, '')
    response.headers.set('x-nonce', nonce)
    response.headers.set(
      'Content-Security-Policy-Report-Only',
      [
        "default-src 'self'",
        `script-src 'self' 'nonce-${nonce}' 'strict-dynamic'`,
        "style-src 'self' 'unsafe-inline'",
        `img-src 'self' data: blob: ${DOMAIN_CONFIG.file} ${DOMAIN_CONFIG.api} ${DOMAIN_CONFIG.site}`,
        "font-src 'self' data:",
        `connect-src 'self' ${DOMAIN_CONFIG.site} ${DOMAIN_CONFIG.api} ${DOMAIN_CONFIG.file} wss://${new URL(DOMAIN_CONFIG.site).host}`,
        "frame-ancestors 'none'",
        "base-uri 'self'",
        "form-action 'self'",
        "object-src 'none'",
        'report-uri /next-api/csp-report/',
      ].join('; '),
    )
  }

  return response
}

// 应用于所有路由
export const config = {
  matcher: ['/((?!api|_next/static|_next/image|favicon.ico).*)']
}
