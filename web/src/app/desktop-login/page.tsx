'use client'

import { useState } from 'react'
import Link from 'next/link'
import { Laptop, ShieldCheck, ArrowLeft } from 'lucide-react'
import { useUser } from '@/contexts/UserContext'
import { useSiteConfig } from '@/contexts/SiteConfigContext'
import { STORAGE_KEYS } from '@/lib/constants'

/**
 * 桌面客户端 SSO 交接页。
 *
 * 网页已登录时生成 2 分钟、一次性的 code，再通过自定义 scheme 交回桌面 App；
 * App 调 /oauth/app/exchange 换取自己的 access + refresh，不把 token 放进 URL。
 */
export default function DesktopLoginPage() {
  const { token, userInfo, refreshAccessToken } = useUser()
  const { config } = useSiteConfig()
  const [code, setCode] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const loggedIn = Boolean(token && userInfo)

  async function requestCode(access: string) {
    const res = await fetch('/next-api/auth/desktop-code/', {
      method: 'POST',
      headers: { Authorization: `Bearer ${access}` },
      credentials: 'same-origin',
    })
    const data = await res.json().catch(() => ({}))
    return { res, data }
  }

  async function generate() {
    if (!loggedIn || !token) {
      setError('请先在网页登录后再授权桌面版')
      return
    }
    setLoading(true)
    setError(null)
    setCode(null)
    try {
      let access = token
      let { res, data } = await requestCode(access)

      // access 过期：refresh 在 HttpOnly Cookie 里，由 BFF 单飞刷新后再试一次
      if (res.status === 401) {
        const refreshed = await refreshAccessToken()
        if (!refreshed) throw new Error('网页登录已过期，请重新登录')
        const stored = window.localStorage.getItem(STORAGE_KEYS.TOKEN)
        access = stored ? JSON.parse(stored) : ''
        if (!access) throw new Error('网页登录已过期，请重新登录')
        ;({ res, data } = await requestCode(access))
      }

      if (!res.ok || !data?.flag || !data?.data?.code) {
        throw new Error(data?.message || '生成桌面登录凭证失败')
      }
      setCode(data.data.code as string)
    } catch (e) {
      setError(e instanceof Error ? e.message : '生成桌面登录凭证失败')
    } finally {
      setLoading(false)
    }
  }

  const deepLink = code
    ? `hanphone://oauth/callback?code=${encodeURIComponent(code)}&provider=desktop`
    : null

  return (
    <div className="min-h-screen bg-[rgb(var(--bg))] text-[rgb(var(--text))] px-6 py-10">
      <div className="mx-auto flex min-h-[calc(100vh-5rem)] max-w-lg flex-col justify-center">
        <Link
          href="/"
          className="mb-8 inline-flex items-center gap-1 text-sm text-[rgb(var(--text-muted))] hover:text-[rgb(var(--primary))]"
        >
          <ArrowLeft className="h-4 w-4" /> 返回博客
        </Link>

        <div className="rounded-2xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-7 shadow-sm">
          <div className="mb-5 flex items-center gap-3">
            <div className="flex h-12 w-12 items-center justify-center rounded-xl bg-[rgb(var(--primary))]/10 text-[rgb(var(--primary))]">
              <Laptop className="h-6 w-6" />
            </div>
            <div>
              <h1 className="text-xl font-bold">桌面版登录</h1>
              <p className="text-xs text-[rgb(var(--text-muted))]">{config.seo.name} · 网页登录态授权</p>
            </div>
          </div>

          {!loggedIn ? (
            <div className="space-y-4">
              <p className="text-sm text-[rgb(var(--text-muted))]">
                请先在网页登录，再回到本页生成桌面版登录凭证。
              </p>
              <Link
                href="/"
                className="inline-flex rounded-xl bg-[rgb(var(--primary))] px-5 py-2.5 text-sm font-medium text-white hover:opacity-90"
              >
                返回首页登录
              </Link>
            </div>
          ) : (
            <div className="space-y-5">
              <div className="flex items-center gap-3 rounded-xl bg-[rgb(var(--bg))] px-3 py-2.5">
                {userInfo?.avatar ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img
                    src={userInfo.avatar}
                    alt=""
                    className="h-9 w-9 rounded-full object-cover"
                  />
                ) : (
                  <div className="flex h-9 w-9 items-center justify-center rounded-full bg-[rgb(var(--primary))]/10 text-sm font-semibold text-[rgb(var(--primary))]">
                    {(userInfo?.nickname || userInfo?.username || '我').slice(0, 1)}
                  </div>
                )}
                <div className="min-w-0">
                  <p className="truncate text-sm font-medium">
                    {userInfo?.nickname || userInfo?.username || '已登录'}
                  </p>
                  <p className="text-xs text-[rgb(var(--text-muted))]">网页当前登录账号</p>
                </div>
              </div>

              <p className="text-sm leading-6 text-[rgb(var(--text-muted))]">
                点击下方按钮会生成一个 <strong className="text-[rgb(var(--text))]">2 分钟有效、只能使用一次</strong> 的登录凭证。
                桌面版打开后会自动完成登录，不需要再次输入密码。
              </p>

              {!code ? (
                <button
                  type="button"
                  onClick={generate}
                  disabled={loading}
                  className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-[rgb(var(--primary))] px-5 py-3 text-sm font-medium text-white transition-opacity hover:opacity-90 disabled:cursor-not-allowed disabled:opacity-60"
                >
                  <ShieldCheck className="h-4 w-4" />
                  {loading ? '正在生成…' : '授权桌面版登录'}
                </button>
              ) : (
                <div className="space-y-3">
                  <a
                    href={deepLink ?? '#'}
                    className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-[rgb(var(--primary))] px-5 py-3 text-sm font-medium text-white transition-opacity hover:opacity-90"
                  >
                    <Laptop className="h-4 w-4" />
                    打开桌面版完成登录
                  </a>
                  <p className="text-center text-xs text-[rgb(var(--text-muted))]">
                    凭证 2 分钟内有效；如果浏览器没有自动跳转，请点击上面的按钮。
                  </p>
                  <button
                    type="button"
                    onClick={generate}
                    disabled={loading}
                    className="w-full text-center text-xs text-[rgb(var(--primary))] hover:underline disabled:opacity-60"
                  >
                    重新生成
                  </button>
                </div>
              )}

              {error && (
                <p className="rounded-lg bg-red-50 px-3 py-2 text-xs text-red-600 dark:bg-red-950/30 dark:text-red-400">
                  {error}
                </p>
              )}
            </div>
          )}
        </div>

        <p className="mt-6 text-center text-xs text-[rgb(var(--text-muted))]">
          桌面版只接收一次性登录凭证，不会读取或复制浏览器的 Cookie。
        </p>
      </div>
    </div>
  )
}
