'use client'

import { useEffect, useState } from 'react'
import { motion } from 'framer-motion'
import {
  Save,
  Loader2,
  User,
  Share2,
  PanelBottom,
  Search,
  Plus,
  Trash2,
} from 'lucide-react'
import { ENDPOINTS } from '@/lib/api'
import apiClient from '@/lib/utils'
import { showAlert } from '@/lib/Alert'
import { ImageField } from '@/components/shared'
import { API_CODE } from '@/lib/constants'
import { useSiteConfig } from '@/contexts/SiteConfigContext'
import {
  cloneDefaultSiteConfig,
  normalizeSiteConfig,
  type SiteConfig,
  type SiteLinkItem,
} from '@/lib/site-config'

type TabKey = 'profile' | 'links' | 'footer' | 'seo'

const TABS: { key: TabKey; label: string; icon: typeof User }[] = [
  { key: 'profile', label: '个人展示资料', icon: User },
  { key: 'links', label: '社交与链接', icon: Share2 },
  { key: 'footer', label: '页脚与备案', icon: PanelBottom },
  { key: 'seo', label: '站点与 SEO', icon: Search },
]

const inputClass =
  'w-full px-3 py-2 rounded-lg border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-sm text-[rgb(var(--text))] focus:outline-none focus:ring-2 focus:ring-[rgb(var(--primary))] transition-all'
const labelClass = 'block text-sm font-medium text-[rgb(var(--text))] mb-1.5'

function Field({
  label,
  hint,
  children,
}: {
  label: string
  hint?: string
  children: React.ReactNode
}) {
  return (
    <div>
      <label className={labelClass}>{label}</label>
      {children}
      {hint && <p className="mt-1 text-xs text-[rgb(var(--text-muted))]">{hint}</p>}
    </div>
  )
}

export default function AdminSiteConfigPage() {
  const [config, setConfig] = useState<SiteConfig>(() => cloneDefaultSiteConfig())
  const [activeTab, setActiveTab] = useState<TabKey>('profile')
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [keywordsText, setKeywordsText] = useState('')
  const { refreshProfile } = useSiteConfig()

  useEffect(() => {
    let mounted = true
    const load = async () => {
      try {
        setLoading(true)
        const res = await apiClient({
          url: ENDPOINTS.ADMIN.SITE_CONFIG,
          method: 'GET',
        })
        if (res.data?.code === API_CODE.SUCCESS && res.data.data) {
          const next = normalizeSiteConfig(res.data.data)
          if (!mounted) return
          setConfig(next)
          setKeywordsText(next.seo.keywords.join('\n'))
        } else {
          showAlert(res.data?.message || '获取站点配置失败', { type: 'error' })
        }
      } catch (error) {
        console.error('获取站点配置失败:', error)
        showAlert('获取站点配置失败', { type: 'error' })
      } finally {
        if (mounted) setLoading(false)
      }
    }
    load()
    return () => {
      mounted = false
    }
  }, [])

  const updateProfile = (field: keyof SiteConfig['profile'], value: string) => {
    setConfig(prev => ({ ...prev, profile: { ...prev.profile, [field]: value } }))
  }

  const updateFooter = (field: keyof SiteConfig['footer'], value: string) => {
    setConfig(prev => ({ ...prev, footer: { ...prev.footer, [field]: value } }))
  }

  const updateSeo = (field: keyof Omit<SiteConfig['seo'], 'author' | 'social' | 'images' | 'keywords'>, value: string) => {
    setConfig(prev => ({ ...prev, seo: { ...prev.seo, [field]: value } }))
  }

  const updateSeoAuthor = (field: keyof SiteConfig['seo']['author'], value: string) => {
    setConfig(prev => ({ ...prev, seo: { ...prev.seo, author: { ...prev.seo.author, [field]: value } } }))
  }

  const updateSeoSocial = (field: keyof SiteConfig['seo']['social'], value: string) => {
    setConfig(prev => ({ ...prev, seo: { ...prev.seo, social: { ...prev.seo.social, [field]: value } } }))
  }

  const updateSeoImages = (field: keyof SiteConfig['seo']['images'], value: string) => {
    setConfig(prev => ({ ...prev, seo: { ...prev.seo, images: { ...prev.seo.images, [field]: value } } }))
  }

  const updateSocialLink = (index: number, field: 'platform' | 'label' | 'url', value: string) => {
    setConfig(prev => ({
      ...prev,
      socialLinks: prev.socialLinks.map((item, i) => (i === index ? { ...item, [field]: value } : item)),
    }))
  }

  const addSocialLink = () => {
    setConfig(prev => ({
      ...prev,
      socialLinks: [...prev.socialLinks, { platform: 'website', label: '', url: '' }],
    }))
  }

  const removeSocialLink = (index: number) => {
    setConfig(prev => ({ ...prev, socialLinks: prev.socialLinks.filter((_, i) => i !== index) }))
  }

  const updateLinkGroup = (
    group: 'externalLinks' | 'internalLinks',
    key: string,
    field: keyof SiteLinkItem,
    value: string
  ) => {
    setConfig(prev => ({
      ...prev,
      [group]: {
        ...prev[group],
        [key]: { ...(prev[group][key] || { href: '', text: '' }), [field]: value },
      },
    }))
  }

  const renameLink = (group: 'externalLinks' | 'internalLinks', oldKey: string, newKey: string) => {
    setConfig(prev => {
      const next: Record<string, SiteLinkItem> = {}
      for (const [k, v] of Object.entries(prev[group])) {
        if (k === oldKey) {
          if (newKey.trim()) next[newKey.trim()] = v
        } else {
          next[k] = v
        }
      }
      return { ...prev, [group]: next }
    })
  }

  const addLink = (group: 'externalLinks' | 'internalLinks') => {
    const base = group === 'externalLinks' ? 'link' : 'page'
    let key = `${base}${Object.keys(config[group]).length + 1}`
    let n = 1
    while (config[group][key]) {
      n += 1
      key = `${base}${Object.keys(config[group]).length + n}`
    }
    setConfig(prev => ({
      ...prev,
      [group]: { ...prev[group], [key]: { href: '', text: '' } },
    }))
  }

  const removeLink = (group: 'externalLinks' | 'internalLinks', key: string) => {
    setConfig(prev => {
      const next = { ...prev[group] }
      delete next[key]
      return { ...prev, [group]: next }
    })
  }

  const handleSave = async () => {
    try {
      setSaving(true)
      const payload: SiteConfig = {
        ...config,
        seo: {
          ...config.seo,
          keywords: keywordsText
            .split(/[,\n，]+/)
            .map(k => k.trim())
            .filter(Boolean),
        },
      }
      const res = await apiClient({
        url: ENDPOINTS.ADMIN.SITE_CONFIG,
        method: 'PUT',
        data: payload,
      })
      if (res.data?.code === API_CODE.SUCCESS) {
        const saved = normalizeSiteConfig(res.data.data || payload)
        setConfig(saved)
        setKeywordsText(saved.seo.keywords.join('\n'))
        showAlert('站点配置保存成功', { type: 'success' })
        await refreshProfile()
      } else {
        showAlert(res.data?.message || '保存失败', { type: 'error' })
      }
    } catch (error) {
      console.error('保存站点配置失败:', error)
      showAlert('保存站点配置失败，请稍后重试', { type: 'error' })
    } finally {
      setSaving(false)
    }
  }

  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-[rgb(var(--bg))]">
        <Loader2 className="h-8 w-8 animate-spin text-[rgb(var(--primary))]" />
      </div>
    )
  }

  return (
    <motion.div
      className="font-sans min-h-screen bg-[rgb(var(--bg))] text-[rgb(var(--text))]"
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
    >
      <main className="w-full max-w-6xl mx-auto lg:px-2 lg:py-2 relative z-10">
        <div className="bg-[rgb(var(--card))] lg:rounded-xl border border-[rgb(var(--border))] shadow-sm overflow-hidden">
          {/* Tab header */}
          <div className="flex items-center justify-between border-b border-[rgb(var(--border))]">
            <div className="flex overflow-x-auto flex-1">
              {TABS.map(tab => {
                const Icon = tab.icon
                const active = activeTab === tab.key
                return (
                  <button
                    key={tab.key}
                    type="button"
                    onClick={() => setActiveTab(tab.key)}
                    className={`flex items-center justify-center gap-2 px-4 py-3 text-sm whitespace-nowrap border-b-2 transition-colors ${
                      active
                        ? 'text-[rgb(var(--primary))] border-[rgb(var(--primary))]'
                        : 'text-[rgb(var(--text-muted))] border-transparent hover:text-[rgb(var(--text))]'
                    }`}
                  >
                    <Icon className="h-4 w-4" />
                    {tab.label}
                  </button>
                )
              })}
            </div>
            <button
              type="button"
              onClick={handleSave}
              disabled={saving}
              className={`m-2 inline-flex items-center gap-2 px-4 py-2 rounded-lg text-sm font-medium transition-colors shrink-0 ${
                saving
                  ? 'bg-[rgb(var(--muted))] text-[rgb(var(--text-muted))]'
                  : 'bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary-hover))] text-white'
              }`}
            >
              {saving ? <Loader2 className="h-4 w-4 animate-spin" /> : <Save className="h-4 w-4" />}
              保存配置
            </button>
          </div>

          <div className="p-5 lg:p-8">
            {activeTab === 'profile' && (
              <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
                <div className="lg:col-span-2">
                  <ImageField
                    label="头像"
                    value={config.profile.avatar}
                    onChange={value => updateProfile('avatar', value)}
                    namespace="blog/personal"
                    round
                    previewSize={96}
                    uploadText="上传头像"
                  />
                </div>
                <Field label="名字 / 昵称">
                  <input
                    className={inputClass}
                    value={config.profile.name}
                    onChange={e => updateProfile('name', e.target.value)}
                  />
                </Field>
                <Field label="技术方向" hint="用中文顿号「、」分隔，关于页最多展示前 4 项">
                  <input
                    className={inputClass}
                    value={config.profile.techDirection}
                    onChange={e => updateProfile('techDirection', e.target.value)}
                  />
                </Field>
                <Field label="个人描述">
                  <textarea
                    rows={3}
                    className={inputClass}
                    value={config.profile.description}
                    onChange={e => updateProfile('description', e.target.value)}
                  />
                </Field>
                <Field label="个性签名">
                  <textarea
                    rows={3}
                    className={inputClass}
                    value={config.profile.signature}
                    onChange={e => updateProfile('signature', e.target.value)}
                  />
                </Field>
              </div>
            )}

            {activeTab === 'links' && (
              <div className="space-y-8">
                {/* 社交链接 */}
                <section>
                  <div className="flex items-center justify-between mb-3">
                    <div>
                      <h2 className="text-base font-semibold">社交 / 联系方式</h2>
                      <p className="text-xs text-[rgb(var(--text-muted))] mt-0.5">
                        展示在首页侧栏与关于页顶部。platform 可使用 email / github / bilibili / x / youtube 等，图标按平台匹配。
                      </p>
                    </div>
                    <button
                      type="button"
                      onClick={addSocialLink}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-[rgb(var(--border))] text-sm hover:bg-[rgb(var(--hover))]"
                    >
                      <Plus className="h-4 w-4" /> 添加
                    </button>
                  </div>
                  <div className="space-y-2">
                    {config.socialLinks.map((link, index) => (
                      <div key={index} className="grid grid-cols-1 md:grid-cols-[140px_1fr_1fr_auto] gap-2 items-center">
                        <input
                          className={inputClass}
                          placeholder="platform"
                          value={link.platform}
                          onChange={e => updateSocialLink(index, 'platform', e.target.value)}
                        />
                        <input
                          className={inputClass}
                          placeholder="显示名称，如 GitHub"
                          value={link.label}
                          onChange={e => updateSocialLink(index, 'label', e.target.value)}
                        />
                        <input
                          className={inputClass}
                          placeholder="链接，如 https://... 或 mailto:..."
                          value={link.url}
                          onChange={e => updateSocialLink(index, 'url', e.target.value)}
                        />
                        <button
                          type="button"
                          onClick={() => removeSocialLink(index)}
                          className="p-2 rounded-lg text-red-500 hover:bg-red-500/10"
                          aria-label="删除社交链接"
                        >
                          <Trash2 className="h-4 w-4" />
                        </button>
                      </div>
                    ))}
                    {config.socialLinks.length === 0 && (
                      <p className="text-sm text-[rgb(var(--text-muted))]">暂无社交链接</p>
                    )}
                  </div>
                </section>

                {/* 外部 / 站内链接 */}
                {([
                  { group: 'externalLinks' as const, title: '外部链接', hint: '关于页底部跳转项，需填写完整 http(s) 地址（releases 会显示下载图标）。' },
                  { group: 'internalLinks' as const, title: '站内链接', hint: '关于页底部站内入口，需以 / 开头（atlas 照片墙 / privateChat 私信有专属图标）。' },
                ]).map(({ group, title, hint }) => (
                  <section key={group}>
                    <div className="flex items-center justify-between mb-3">
                      <div>
                        <h2 className="text-base font-semibold">{title}</h2>
                        <p className="text-xs text-[rgb(var(--text-muted))] mt-0.5">{hint}</p>
                      </div>
                      <button
                        type="button"
                        onClick={() => addLink(group)}
                        className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-[rgb(var(--border))] text-sm hover:bg-[rgb(var(--hover))]"
                      >
                        <Plus className="h-4 w-4" /> 添加
                      </button>
                    </div>
                    <div className="space-y-2">
                      {Object.entries(config[group]).map(([key, item]) => (
                        <div key={key} className="grid grid-cols-1 md:grid-cols-[150px_1fr_1fr_auto] gap-2 items-center">
                          <input
                            className={inputClass}
                            placeholder="标识 key"
                            defaultValue={key}
                            onBlur={e => {
                              const next = e.target.value.trim()
                              if (next && next !== key) renameLink(group, key, next)
                            }}
                          />
                          <input
                            className={inputClass}
                            placeholder="显示名称"
                            value={item.text}
                            onChange={e => updateLinkGroup(group, key, 'text', e.target.value)}
                          />
                          <input
                            className={inputClass}
                            placeholder={group === 'internalLinks' ? '/atlas' : 'https://...'}
                            value={item.href}
                            onChange={e => updateLinkGroup(group, key, 'href', e.target.value)}
                          />
                          <button
                            type="button"
                            onClick={() => removeLink(group, key)}
                            className="p-2 rounded-lg text-red-500 hover:bg-red-500/10"
                            aria-label="删除链接"
                          >
                            <Trash2 className="h-4 w-4" />
                          </button>
                        </div>
                      ))}
                      {Object.keys(config[group]).length === 0 && (
                        <p className="text-sm text-[rgb(var(--text-muted))]">暂无链接</p>
                      )}
                    </div>
                  </section>
                ))}
              </div>
            )}

            {activeTab === 'footer' && (
              <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
                <div className="lg:col-span-2">
                  <ImageField
                    label="公众号二维码"
                    value={config.footer.qrImage}
                    onChange={value => updateFooter('qrImage', value)}
                    namespace="blog/personal"
                    previewSize={160}
                    uploadText="上传二维码"
                  />
                </div>
                <Field label="联系邮箱">
                  <input
                    className={inputClass}
                    value={config.footer.email}
                    onChange={e => updateFooter('email', e.target.value)}
                  />
                </Field>
                <Field label="GitHub 链接">
                  <input
                    className={inputClass}
                    value={config.footer.github}
                    onChange={e => updateFooter('github', e.target.value)}
                  />
                </Field>
                <Field label="Bilibili 链接">
                  <input
                    className={inputClass}
                    value={config.footer.bilibili}
                    onChange={e => updateFooter('bilibili', e.target.value)}
                  />
                </Field>
                <Field label="客户端下载 / Releases 链接">
                  <input
                    className={inputClass}
                    value={config.footer.releasesUrl}
                    onChange={e => updateFooter('releasesUrl', e.target.value)}
                  />
                </Field>
                <Field label="ICP 备案号">
                  <input
                    className={inputClass}
                    value={config.footer.icpNumber}
                    onChange={e => updateFooter('icpNumber', e.target.value)}
                  />
                </Field>
                <Field label="ICP 备案链接">
                  <input
                    className={inputClass}
                    value={config.footer.icpUrl}
                    onChange={e => updateFooter('icpUrl', e.target.value)}
                  />
                </Field>
                <Field label="公安备案号">
                  <input
                    className={inputClass}
                    value={config.footer.psbNumber}
                    onChange={e => updateFooter('psbNumber', e.target.value)}
                  />
                </Field>
                <Field label="公安备案链接">
                  <input
                    className={inputClass}
                    value={config.footer.psbUrl}
                    onChange={e => updateFooter('psbUrl', e.target.value)}
                  />
                </Field>
                <Field label="站点开始运行时间" hint="ISO 8601，例如 2025-01-01T00:00:00+08:00">
                  <input
                    className={inputClass}
                    value={config.footer.siteStartDate}
                    onChange={e => updateFooter('siteStartDate', e.target.value)}
                  />
                </Field>
              </div>
            )}

            {activeTab === 'seo' && (
              <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
                <Field label="站点名称">
                  <input
                    className={inputClass}
                    value={config.seo.name}
                    onChange={e => updateSeo('name', e.target.value)}
                  />
                </Field>
                <Field label="站点短名（PWA / manifest）">
                  <input
                    className={inputClass}
                    value={config.seo.shortName}
                    onChange={e => updateSeo('shortName', e.target.value)}
                  />
                </Field>
                <div className="lg:col-span-2">
                  <Field label="站点描述（SEO / Open Graph / RSS）">
                    <textarea
                      rows={3}
                      className={inputClass}
                      value={config.seo.description}
                      onChange={e => updateSeo('description', e.target.value)}
                    />
                  </Field>
                </div>
                <div className="lg:col-span-2">
                  <Field label="SEO 关键词" hint="逗号或换行分隔；会与各页面自身关键词合并">
                    <textarea
                      rows={5}
                      className={inputClass}
                      value={keywordsText}
                      onChange={e => setKeywordsText(e.target.value)}
                    />
                  </Field>
                </div>
                <Field label="作者名">
                  <input
                    className={inputClass}
                    value={config.seo.author.name}
                    onChange={e => updateSeoAuthor('name', e.target.value)}
                  />
                </Field>
                <Field label="作者备用名">
                  <input
                    className={inputClass}
                    value={config.seo.author.alternateName}
                    onChange={e => updateSeoAuthor('alternateName', e.target.value)}
                  />
                </Field>
                <Field label="作者邮箱" hint="同时用于用户协议 / 隐私条款的联系方式（留空则回落到页脚联系邮箱）">
                  <input
                    className={inputClass}
                    value={config.seo.author.email}
                    onChange={e => updateSeoAuthor('email', e.target.value)}
                  />
                </Field>
                <Field label="站点分类（meta category）">
                  <input
                    className={inputClass}
                    value={config.seo.category}
                    onChange={e => updateSeo('category', e.target.value)}
                  />
                </Field>
                <Field label="SEO GitHub 地址">
                  <input
                    className={inputClass}
                    value={config.seo.social.github}
                    onChange={e => updateSeoSocial('github', e.target.value)}
                  />
                </Field>
                <Field label="SEO Twitter / X 账号">
                  <input
                    className={inputClass}
                    value={config.seo.social.twitter}
                    onChange={e => updateSeoSocial('twitter', e.target.value)}
                  />
                </Field>
                <Field label="SEO Bilibili 地址">
                  <input
                    className={inputClass}
                    value={config.seo.social.bilibili}
                    onChange={e => updateSeoSocial('bilibili', e.target.value)}
                  />
                </Field>
                <Field label="OG Image 路径或地址">
                  <input
                    className={inputClass}
                    value={config.seo.images.ogImage}
                    onChange={e => updateSeoImages('ogImage', e.target.value)}
                  />
                </Field>
                <Field label="结构化数据头像路径或地址">
                  <input
                    className={inputClass}
                    value={config.seo.images.avatar}
                    onChange={e => updateSeoImages('avatar', e.target.value)}
                  />
                </Field>
                <Field label="Favicon 路径或地址">
                  <input
                    className={inputClass}
                    value={config.seo.images.favicon}
                    onChange={e => updateSeoImages('favicon', e.target.value)}
                  />
                </Field>
                <Field label="locale">
                  <input
                    className={inputClass}
                    value={config.seo.locale}
                    onChange={e => updateSeo('locale', e.target.value)}
                  />
                </Field>
                <Field label="语言（html lang）">
                  <input
                    className={inputClass}
                    value={config.seo.language}
                    onChange={e => updateSeo('language', e.target.value)}
                  />
                </Field>
              </div>
            )}
          </div>
        </div>
      </main>
    </motion.div>
  )
}
