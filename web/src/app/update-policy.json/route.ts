import { NextResponse } from 'next/server'

export const dynamic = 'force-dynamic'
export const runtime = 'nodejs'

/**
 * 客户端「最低可用版本」策略。
 *
 * App 启动检查更新时读它：当前版本低于 `minVersion` 就弹**不可关闭**的强制更新框。
 * 改这里比发版快 —— 出事时把 minVersion 提上去，老客户端下次启动就要求升级。
 *
 * 值从环境变量读（改完重启 client-blog 即可，不用重新构建）：
 *   UPDATE_MIN_ANDROID / UPDATE_MIN_FLUTTER  必填的版本号，留空则不下发该项（不强制）
 *   UPDATE_NOTE_ANDROID / UPDATE_NOTE_FLUTTER 可选说明
 *
 * 只放版本号，不放任何敏感信息。客户端读不到时按「不强制」处理，避免网络问题把人锁死。
 */
export async function GET() {
  const android = process.env.UPDATE_MIN_ANDROID?.trim() ?? ''
  const flutter = process.env.UPDATE_MIN_FLUTTER?.trim() ?? ''

  const body: Record<string, { minVersion: string; note?: string }> = {}
  if (android) {
    body.android = {
      minVersion: android,
      note: process.env.UPDATE_NOTE_ANDROID?.trim() || undefined,
    }
  }
  if (flutter) {
    body.flutter = {
      minVersion: flutter,
      note: process.env.UPDATE_NOTE_FLUTTER?.trim() || undefined,
    }
  }

  return NextResponse.json(body, { headers: { 'Cache-Control': 'no-store' } })
}
