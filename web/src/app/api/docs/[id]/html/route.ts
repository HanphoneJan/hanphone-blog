import { NextResponse } from 'next/server'

const API_BASE_URL = process.env.NEXT_PUBLIC_API_BASE_URL || 'http://localhost:8090/api'

export const dynamic = 'force-dynamic'

/**
 * 文库原始 HTML 文档（仅用于阅读页 sandboxed iframe）。
 * 响应始终带 CSP sandbox（不含 allow-same-origin），脚本只能在唯一不透明源里运行，
 * 无法读取本站 Cookie / localStorage，也无法以本站身份调用 API。
 */
export async function GET(
  _request: Request,
  { params }: { params: Promise<{ id: string }> }
) {
  try {
    const { id } = await params
    const res = await fetch(`${API_BASE_URL}/docs/${encodeURIComponent(id)}/html`, {
      cache: 'no-store',
    })
    if (!res.ok) {
      return new NextResponse('Document not found', { status: res.status })
    }
    const html = await res.text()
    return new NextResponse(html, {
      status: 200,
      headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Security-Policy':
          'sandbox allow-scripts allow-popups allow-popups-to-escape-sandbox',
        'Cache-Control': 'public, max-age=300',
      },
    })
  } catch {
    return new NextResponse('Failed to load document', { status: 500 })
  }
}
