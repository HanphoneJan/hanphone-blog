import {
  Briefcase,
  BookOpen,
  FileText,
  Home,
  Image as ImageIcon,
  Link as LinkIcon,
  MessageSquare,
  Notebook,
  Radar,
  Settings,
  Star,
  User,
  UserCircle,
  type LucideIcon
} from 'lucide-react'
import { ROUTES } from '@/lib/constants'

export type AdminNavGroupKey = 'overview' | 'content' | 'community' | 'resources' | 'system'

export interface AdminNavItem {
  key: string
  label: string
  href: string
  icon: LucideIcon
  /** 精确匹配路径（避免 /admin 命中所有 /admin/*） */
  exact?: boolean
}

export interface AdminNavGroup {
  key: AdminNavGroupKey
  label: string
  items: AdminNavItem[]
}

/**
 * 后台侧栏唯一配置源（桌面端/移动端共用）。
 *
 * 分组只用于界面导航，URL 保持短资源路径：
 * 博客的分类/标签/新建收在 /admin/blogs/* 下，在博客页面顶部用 Tabs 切换。
 */
export const ADMIN_NAV_GROUPS: AdminNavGroup[] = [
  {
    key: 'overview',
    label: '总览',
    items: [
      { key: 'home', label: '后台首页', href: ROUTES.ADMIN_DEFAULT, icon: Home, exact: true }
    ]
  },
  {
    key: 'content',
    label: '内容',
    items: [
      { key: 'blogs', label: '博客', href: ROUTES.ADMIN_BLOGS, icon: FileText },
      { key: 'essays', label: '随笔', href: ROUTES.ADMIN_ESSAYS, icon: Notebook },
      { key: 'docs', label: '文库', href: ROUTES.ADMIN_DOCS, icon: BookOpen },
      { key: 'projects', label: '项目', href: ROUTES.ADMIN_PROJECTS, icon: Briefcase }
    ]
  },
  {
    key: 'community',
    label: '互动',
    items: [
      { key: 'comments', label: '评论', href: ROUTES.ADMIN_COMMENTS, icon: MessageSquare },
      { key: 'links', label: '友链', href: ROUTES.ADMIN_LINKS, icon: LinkIcon }
    ]
  },
  {
    key: 'resources',
    label: '资源与数据',
    items: [
      { key: 'files', label: '文件', href: ROUTES.ADMIN_BLOG_FILES, icon: ImageIcon },
      { key: 'insight', label: '热点聚合', href: ROUTES.ADMIN_INSIGHT, icon: Radar },
      { key: 'stars', label: 'GitHub Stars', href: ROUTES.ADMIN_STARS, icon: Star }
    ]
  },
  {
    key: 'system',
    label: '系统',
    items: [
      { key: 'users', label: '用户', href: ROUTES.ADMIN_USERS, icon: User },
      { key: 'personal', label: '个人中心', href: ROUTES.ADMIN_PERSONAL, icon: UserCircle },
      { key: 'site', label: '站点设置', href: ROUTES.ADMIN_SITE, icon: Settings }
    ]
  }
]

export function normalizeAdminPath(pathname: string): string {
  const trimmed = pathname.replace(/\/+$/, '')
  return trimmed === '' ? '/' : trimmed
}

/** 当前路径是否命中某菜单项：默认支持子路径，exact 时只认完全相同路径 */
export function isAdminNavItemActive(item: AdminNavItem, pathname: string): boolean {
  const current = normalizeAdminPath(pathname)
  const target = normalizeAdminPath(item.href)
  if (item.exact) return current === target
  return current === target || current.startsWith(`${target}/`)
}

/** 当前路径所属分组，用于移动端手风琴默认展开与桌面端分组高亮 */
export function findActiveAdminGroupKey(pathname: string): AdminNavGroupKey | null {
  const group = ADMIN_NAV_GROUPS.find(group =>
    group.items.some(item => isAdminNavItemActive(item, pathname))
  )
  return group?.key ?? null
}
