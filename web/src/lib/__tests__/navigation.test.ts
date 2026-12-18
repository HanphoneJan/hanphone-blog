import { describe, expect, it } from 'vitest'
import { MENU_ITEMS, type MenuItem } from '@/lib/navigation'

function flatten(items: MenuItem[]): MenuItem[] {
  return items.flatMap(item => [item, ...(item.children ? flatten(item.children) : [])])
}

describe('navigation menu', () => {
  it('按信息架构展示一级菜单，每个下拉最多 4 项', () => {
    expect(MENU_ITEMS.map(item => item.authName)).toEqual([
      '首页',
      '归档',
      '项目',
      '随笔',
      '发现',
      '资源',
      '交流',
      '关于'
    ])
    for (const item of MENU_ITEMS) {
      if (item.children) {
        expect(item.children.length).toBeGreaterThanOrEqual(2)
        expect(item.children.length).toBeLessThanOrEqual(4)
      }
    }
  })

  it('发现中开源项目排在 GitHub Stars 之前', () => {
    const discover = MENU_ITEMS.find(item => item.authName === '发现')
    expect(discover?.children?.map(child => child.authName)).toEqual([
      '热点聚合',
      '开源项目',
      'GitHub Stars'
    ])
  })

  it('友链归入关于，资源与交流子项保持原路由', () => {
    const about = MENU_ITEMS.find(item => item.authName === '关于')
    expect(about?.children?.find(child => child.path === 'links')?.authName).toBe('友链')
    const resources = MENU_ITEMS.find(item => item.authName === '资源')
    expect(resources?.children?.map(child => child.path)).toEqual(['docs', 'atlas', 'music'])
    const community = MENU_ITEMS.find(item => item.authName === '交流')
    expect(community?.children?.map(child => child.path)).toEqual([
      'messages',
      'chat/public',
      'chat'
    ])
  })

  it('菜单 id 唯一且路径不重复，只有外站/独立页在新窗口打开', () => {
    const all = flatten(MENU_ITEMS)
    expect(new Set(all.map(item => item.id)).size).toBe(all.length)
    const leafPaths = all.filter(item => !item.children?.length && item.path).map(item => item.path)
    expect(new Set(leafPaths).size).toBe(leafPaths.length)
    expect(all.filter(item => item.newTab).map(item => item.path).sort()).toEqual([
      'atlas',
      'chat',
      'chat/public'
    ])
  })
})
