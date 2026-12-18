import type { Metadata } from 'next'
import BackgroundImage from '@/components/BackgroundImage'

export const metadata: Metadata = {
  title: '登录 / 注册',
  robots: { index: false, follow: false }
}

/**
 * 独立的登录/注册路由组：不套 Header / Sidebar，但沿用主站背景图与遮罩，
 * 让页面态表单和弹窗态表单的视觉一致；内容必须 relative z-10 盖在背景之上。
 */
export default function AuthLayout({
  children
}: Readonly<{
  children: React.ReactNode
}>) {
  return (
    <div className="min-h-screen text-[rgb(var(--text))]">
      <BackgroundImage />
      <div className="relative z-10">{children}</div>
    </div>
  )
}
