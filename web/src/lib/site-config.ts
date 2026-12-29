/**
 * 站点展示配置（后端 GET /site-config）。
 * 这里只保留读取失败时的兜底默认值，线上以数据库配置为准，后台 `/admin/site` 可编辑。
 */
import { PICTURE_BASE_URL } from './api'
import { DOMAIN_CONFIG } from './config'

export interface SiteProfile {
  name: string
  avatar: string
  description: string
  techDirection: string
  signature: string
}

export interface SocialLink {
  platform: string
  url: string
  label: string
}

export interface SiteLinkItem {
  href: string
  text: string
}

export interface SiteFooterConfig {
  qrImage: string
  email: string
  github: string
  bilibili: string
  icpUrl: string
  icpNumber: string
  psbUrl: string
  psbNumber: string
  releasesUrl: string
  siteStartDate: string
}

export interface SiteSeoConfig {
  name: string
  shortName: string
  description: string
  keywords: string[]
  author: {
    name: string
    alternateName: string
    email: string
  }
  social: {
    github: string
    twitter: string
    bilibili: string
  }
  images: {
    ogImage: string
    avatar: string
    favicon: string
  }
  locale: string
  language: string
  category: string
}

export interface SiteConfig {
  profile: SiteProfile
  socialLinks: SocialLink[]
  externalLinks: Record<string, SiteLinkItem>
  internalLinks: Record<string, SiteLinkItem>
  footer: SiteFooterConfig
  seo: SiteSeoConfig
}

export const DEFAULT_SITE_CONFIG: SiteConfig = {
  profile: {
    name: '寒枫',
    avatar: `${PICTURE_BASE_URL}/images/zhuxun.jpg`,
    description: '一个焦虑于找工作的大学生',
    techDirection: 'Agent应用、全栈开发',
    signature: '不鹜于虚声',
  },
  socialLinks: [
    { platform: 'email', url: 'mailto:janhizian@qq.com', label: 'Email' },
    { platform: 'github', url: 'https://github.com/HanphoneJan/', label: 'GitHub' },
    { platform: 'bilibili', url: 'https://space.bilibili.com/649062555/', label: 'Bilibili' },
  ],
  externalLinks: {
    docs: { href: `${DOMAIN_CONFIG.docs}/`, text: '技术文档站' },
    releases: { href: 'https://github.com/HanphoneJan/hanphone-blog/releases', text: '客户端下载' },
  },
  internalLinks: {
    atlas: { href: '/atlas', text: '照片墙' },
    privateChat: { href: '/chat', text: '私信' },
  },
  footer: {
    qrImage: `${PICTURE_BASE_URL}/images/云林有风公众号.jpg`,
    email: 'Janhizian@163.com',
    github: 'https://github.com/HanphoneJan/',
    bilibili: 'https://space.bilibili.com/649062555/',
    icpUrl: 'https://beian.miit.gov.cn/',
    icpNumber: '粤ICP备2024325722号-2',
    psbUrl: 'https://beian.mps.gov.cn/#/query/webSearch?code=44128302000378',
    psbNumber: '粤公网安备44128302000378号',
    releasesUrl: 'https://github.com/HanphoneJan/hanphone-blog/releases',
    siteStartDate: '2025-01-01T00:00:00+08:00',
  },
  seo: {
    name: '云林有风',
    shortName: '云林有风',
    description:
      "寒枫的个人博客 | Hanphone's Blog | 分享Agent开发、前端开发、全栈开发、机器学习等技术文章，记录项目经验、生活经历，探究AI应用，探索自我发展。",
    keywords: [
      '寒枫',
      '云林有风',
      'Hanphone',
      '个人博客',
      '技术博客',
      '前端开发',
      'React',
      'Next.js',
      'TypeScript',
      'Node.js',
      'Python',
      'Java',
      'Javascript',
      '全栈开发',
      '后端有风',
      '机器学习',
      'Web开发',
      '编程学习',
      '技术分享',
    ],
    author: {
      name: '寒枫',
      alternateName: 'Hanphone',
      email: 'janhizian@qq.com',
    },
    social: {
      github: 'https://github.com/hanphonejan',
      twitter: '@hanphone',
      bilibili: '',
    },
    images: {
      ogImage: '/og-image.png',
      avatar: '/avatar.png',
      favicon: '/favicon.ico',
    },
    locale: 'zh_CN',
    language: 'zh-CN',
    category: 'technology',
  },
}

/** 深拷贝兜底数据，避免调用方直接改到模块级常量 */
export function cloneDefaultSiteConfig(): SiteConfig {
  return JSON.parse(JSON.stringify(DEFAULT_SITE_CONFIG)) as SiteConfig
}

function str(value: unknown, fallback: string): string {
  return typeof value === 'string' ? value : fallback
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value)
}

function normalizeLinks(raw: unknown, fallback: Record<string, SiteLinkItem>): Record<string, SiteLinkItem> {
  if (!isRecord(raw)) return { ...fallback }
  const out: Record<string, SiteLinkItem> = {}
  for (const [key, value] of Object.entries(raw)) {
    if (!isRecord(value)) continue
    out[key] = {
      href: str(value.href, ''),
      text: str(value.text, ''),
    }
  }
  return out
}

/** 把接口返回（或缓存旧结构）归一化为完整配置，避免缺字段导致页面崩溃 */
export function normalizeSiteConfig(raw: unknown): SiteConfig {
  const d = DEFAULT_SITE_CONFIG
  if (!isRecord(raw)) return cloneDefaultSiteConfig()

  const profile = isRecord(raw.profile) ? raw.profile : {}
  const footer = isRecord(raw.footer) ? raw.footer : {}
  const seo = isRecord(raw.seo) ? raw.seo : {}
  const seoAuthor = isRecord(seo.author) ? seo.author : {}
  const seoSocial = isRecord(seo.social) ? seo.social : {}
  const seoImages = isRecord(seo.images) ? seo.images : {}

  const socialLinks: SocialLink[] = Array.isArray(raw.socialLinks)
    ? raw.socialLinks
        .filter(isRecord)
        .map(item => ({
          platform: str(item.platform, ''),
          url: str(item.url, ''),
          label: str(item.label, ''),
        }))
        .filter(item => item.platform.length > 0)
    : [...d.socialLinks]

  const keywords = Array.isArray(seo.keywords)
    ? seo.keywords.filter((k): k is string => typeof k === 'string' && k.trim().length > 0)
    : [...d.seo.keywords]

  return {
    profile: {
      name: str(profile.name, d.profile.name),
      avatar: str(profile.avatar, d.profile.avatar),
      description: str(profile.description, d.profile.description),
      techDirection: str(profile.techDirection, d.profile.techDirection),
      signature: str(profile.signature, d.profile.signature),
    },
    socialLinks,
    externalLinks: normalizeLinks(raw.externalLinks, d.externalLinks),
    internalLinks: normalizeLinks(raw.internalLinks, d.internalLinks),
    footer: {
      qrImage: str(footer.qrImage, d.footer.qrImage),
      email: str(footer.email, d.footer.email),
      github: str(footer.github, d.footer.github),
      bilibili: str(footer.bilibili, d.footer.bilibili),
      icpUrl: str(footer.icpUrl, d.footer.icpUrl),
      icpNumber: str(footer.icpNumber, d.footer.icpNumber),
      psbUrl: str(footer.psbUrl, d.footer.psbUrl),
      psbNumber: str(footer.psbNumber, d.footer.psbNumber),
      releasesUrl: str(footer.releasesUrl, d.footer.releasesUrl),
      siteStartDate: str(footer.siteStartDate, d.footer.siteStartDate),
    },
    seo: {
      name: str(seo.name, d.seo.name),
      shortName: str(seo.shortName, d.seo.shortName),
      description: str(seo.description, d.seo.description),
      keywords,
      author: {
        name: str(seoAuthor.name, d.seo.author.name),
        alternateName: str(seoAuthor.alternateName, d.seo.author.alternateName),
        email: str(seoAuthor.email, d.seo.author.email),
      },
      social: {
        github: str(seoSocial.github, d.seo.social.github),
        twitter: str(seoSocial.twitter, d.seo.social.twitter),
        bilibili: str(seoSocial.bilibili, d.seo.social.bilibili),
      },
      images: {
        ogImage: str(seoImages.ogImage, d.seo.images.ogImage),
        avatar: str(seoImages.avatar, d.seo.images.avatar),
        favicon: str(seoImages.favicon, d.seo.images.favicon),
      },
      locale: str(seo.locale, d.seo.locale),
      language: str(seo.language, d.seo.language),
      category: str(seo.category, d.seo.category),
    },
  }
}
