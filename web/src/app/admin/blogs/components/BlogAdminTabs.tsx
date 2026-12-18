'use client'

import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { Plus } from 'lucide-react'
import { normalizeAdminPath } from '@/lib/adminNavigation'

const TABS = [
  { href: '/admin/blogs', label: '列表' },
  { href: '/admin/blogs/categories', label: '分类' },
  { href: '/admin/blogs/tags', label: '标签' }
]

/** 博客模块二级导航：列表 / 分类 / 标签 + 撰写博客；编辑页不显示 */
export default function BlogAdminTabs() {
  const pathname = normalizeAdminPath(usePathname() || '')

  if (pathname === '/admin/blogs/new' || pathname.startsWith('/admin/blogs/new/')) {
    return null
  }

  return (
    <div className="sticky top-0 z-30 flex flex-wrap items-center justify-between gap-2 border-b border-[rgb(var(--border))] bg-[rgb(var(--bg))]/95 px-3 py-2 backdrop-blur-sm">
      <nav className="flex items-center gap-1" aria-label="博客管理导航">
        {TABS.map(tab => {
          const active = pathname === tab.href
          return (
            <Link
              key={tab.href}
              href={tab.href}
              aria-current={active ? 'page' : undefined}
              className={`rounded-lg px-3 py-1.5 text-sm transition-colors ${
                active
                  ? 'bg-[rgb(var(--primary))]/10 font-medium text-[rgb(var(--primary))]'
                  : 'text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))] hover:text-[rgb(var(--text))]'
              }`}
            >
              {tab.label}
            </Link>
          )
        })}
      </nav>
      <Link
        href="/admin/blogs/new"
        className="inline-flex items-center gap-1 rounded-lg bg-[rgb(var(--primary))] px-3 py-1.5 text-sm text-white transition-colors hover:bg-[rgb(var(--primary)/0.9)]"
      >
        <Plus className="h-4 w-4" />
        撰写博客
      </Link>
    </div>
  )
}
