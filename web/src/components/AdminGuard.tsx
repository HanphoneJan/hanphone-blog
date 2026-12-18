'use client'
import { useEffect } from 'react'
import { usePathname, useRouter } from 'next/navigation'
import { Loader2 } from 'lucide-react'
import { useUser } from '@/contexts/UserContext'
import { buildLoginUrl, buildNoAdminErrorUrl } from '@/lib/adminRedirect'

interface AdminGuardProps {
  children: React.ReactNode
}

/**
 * 后台路由鉴权闸门：
 * - UserContext 在挂载 effect 里才从 localStorage 恢复登录态，因此 token 初始为 null；
 *   必须等 authReady 为 true 后再判断，避免把已登录的管理员误弹回登录页。
 * - 未登录跳 /login?next=...；已登录但非管理员跳 /error。
 * - 鉴权完成前只渲染占位，绝不闪出后台内容。
 */
export default function AdminGuard({ children }: AdminGuardProps) {
  const { authReady, token, administrator } = useUser()
  const pathname = usePathname()
  const router = useRouter()

  const authorized = authReady && !!token && administrator

  useEffect(() => {
    // 登录态尚未从 localStorage 恢复完成，先不判断
    if (!authReady) return

    if (!token) {
      router.replace(buildLoginUrl(pathname))
      return
    }
    if (!administrator) {
      router.replace(buildNoAdminErrorUrl())
    }
  }, [authReady, token, administrator, pathname, router])

  if (!authorized) {
    return (
      <div className="flex min-h-dvh w-full flex-col items-center justify-center gap-3 bg-[rgb(var(--bg))] text-[rgb(var(--text))]">
        <Loader2 className="h-6 w-6 animate-spin text-[rgb(var(--primary))]" />
        <span className="text-sm text-[rgb(var(--text-muted))]">正在校验登录状态…</span>
      </div>
    )
  }

  return <>{children}</>
}
