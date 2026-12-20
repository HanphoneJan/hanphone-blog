import { describe, expect, it } from 'vitest'
import {
  ADMIN_NAV_GROUPS,
  findActiveAdminGroupKey,
  isAdminNavItemActive
} from '@/lib/adminNavigation'

describe('admin navigation', () => {
  it('按总览/内容/互动/资源与数据/系统分组，菜单精简为 13 项', () => {
    expect(ADMIN_NAV_GROUPS.map(group => group.label)).toEqual([
      '总览',
      '内容',
      '互动',
      '资源与数据',
      '系统'
    ])
    expect(ADMIN_NAV_GROUPS.map(group => group.items.map(item => item.label))).toEqual([
      ['后台首页'],
      ['博客', '随笔', '文库', '项目'],
      ['评论', '友链'],
      ['文件', '热点聚合', 'GitHub Stars'],
      ['用户', '个人中心', '站点设置']
    ])
    expect(ADMIN_NAV_GROUPS.flatMap(group => group.items)).toHaveLength(13)
  })

  it('博客模块的路由都归入博客菜单项', () => {
    const blogs = ADMIN_NAV_GROUPS[1].items[0]
    expect(blogs.href).toBe('/admin/blogs')
    expect(isAdminNavItemActive(blogs, '/admin/blogs')).toBe(true)
    expect(isAdminNavItemActive(blogs, '/admin/blogs/categories')).toBe(true)
    expect(isAdminNavItemActive(blogs, '/admin/blogs/tags')).toBe(true)
    expect(isAdminNavItemActive(blogs, '/admin/blogs/new')).toBe(true)
    expect(isAdminNavItemActive(blogs, '/admin/essays')).toBe(false)
  })

  it('后台首页只精确匹配 /admin，不抢占其它后台页面', () => {
    const home = ADMIN_NAV_GROUPS[0].items[0]
    expect(isAdminNavItemActive(home, '/admin')).toBe(true)
    expect(isAdminNavItemActive(home, '/admin/')).toBe(true)
    expect(isAdminNavItemActive(home, '/admin/blogs')).toBe(false)
  })

  it('每个路径都能定位到唯一分组，菜单 href 不重复', () => {
    const items = ADMIN_NAV_GROUPS.flatMap(group => group.items)
    expect(new Set(items.map(item => item.href)).size).toBe(items.length)
    expect(findActiveAdminGroupKey('/admin/blogs/categories')).toBe('content')
    expect(findActiveAdminGroupKey('/admin/files')).toBe('resources')
    expect(findActiveAdminGroupKey('/admin/personal')).toBe('system')
  })
})
