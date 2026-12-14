import { NextResponse } from 'next/server'

export const dynamic = 'force-dynamic'
export const runtime = 'nodejs'

/**
 * 客户端「最低可用版本」策略。
 *
 * App 启动检查更新时会读这个文件：当前版本低于 `minVersion` 就弹不可关闭的
 * 强制更新框（只留「立即更新」）。改这里比发版快 —— 出事时把 minVersion 提上去，
 * 老客户端下次启动就会要求升级。
 *
 * 只放版本号，不放任何敏感信息。客户端读不到时按「不强制」处理，避免网络问题把人锁死。
 */
export async function GET() {
  return NextResponse.json(
    {
      android: {
        minVersion: '1.5.0',
        note: '1.5.0 起更换了正式签名，旧版本需卸载后重新安装',
      },
      flutter: {
        minVersion: '1.2.0',
        note: '1.2.0 起下载安装包会校验 SHA-256',
      },
    },
    { headers: { 'Cache-Control': 'no-store' } },
  )
}
