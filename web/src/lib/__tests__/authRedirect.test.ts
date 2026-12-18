import { describe, expect, it } from 'vitest'
import { getSafeRedirect } from '@/lib/authRedirect'

describe('getSafeRedirect', () => {
  it('保留合法站内路径（含查询串与锚点）', () => {
    expect(getSafeRedirect('/admin/blogs')).toBe('/admin/blogs')
    expect(getSafeRedirect('/admin/blogs?tab=all')).toBe('/admin/blogs?tab=all')
    expect(getSafeRedirect('/login#form')).toBe('/login#form')
  })

  it('空值回退到首页', () => {
    expect(getSafeRedirect(null)).toBe('/')
    expect(getSafeRedirect(undefined)).toBe('/')
    expect(getSafeRedirect('')).toBe('/')
  })

  it('拒绝协议相对、绝对 URL 与脚本协议，避免开放重定向', () => {
    expect(getSafeRedirect('//evil.example.com')).toBe('/')
    expect(getSafeRedirect('https://evil.example.com')).toBe('/')
    expect(getSafeRedirect('javascript:alert(1)')).toBe('/')
    expect(getSafeRedirect('admin/blogs')).toBe('/')
  })

  it('拒绝反斜杠与控制字符', () => {
    expect(getSafeRedirect('/\\evil.example.com')).toBe('/')
    expect(getSafeRedirect('/admin\nSet-Cookie:x')).toBe('/')
    expect(getSafeRedirect('/admin\tblogs')).toBe('/')
  })

  it('支持自定义 fallback', () => {
    expect(getSafeRedirect(null, '/login')).toBe('/login')
    expect(getSafeRedirect('//evil', '/login')).toBe('/login')
  })
})
