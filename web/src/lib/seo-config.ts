import type { Metadata } from 'next'
import { getSiteConfig } from '@/lib/site-config-server'
import { SITE_URL as CONFIG_SITE_URL } from '@/lib/config'

/**
 * 站点 URL 来自 config/domains.json 生成的 lib/config.ts，其余站点身份 / SEO 信息
 * 均来自后端 `/site-config`（管理端 `/admin/site` 可编辑）。
 */
export const SITE_URL = CONFIG_SITE_URL

const IMAGE = {
  OG_IMAGE_WIDTH: 1200,
  OG_IMAGE_HEIGHT: 630,
} as const

export interface CreateMetadataOptions {
  /** 页面关键词 */
  keywords?: string[] | string
  /** 页面路径（用于生成 canonical URL） */
  path?: string
  /** 是否使用绝对标题（不添加站点名后缀） */
  absolute?: boolean
  /** 文章类型（用于文章详情页） */
  type?: 'website' | 'article'
  /** 文章发布时间（仅 article 类型有效） */
  publishedTime?: string
  /** 文章作者（仅 article 类型有效） */
  authors?: string[]
  /** OG 图片 URL */
  ogImage?: string
  /** 是否允许搜索引擎索引 */
  noIndex?: boolean
}

/**
 * 统一的 Metadata 创建函数（异步读取后端站点配置）。
 * 所有页面的 metadata 都应通过此函数创建，确保格式统一。
 */
export async function createMetadata(
  title: string,
  description: string,
  options: CreateMetadataOptions = {}
): Promise<Metadata> {
  const { seo } = await getSiteConfig()
  const {
    keywords = [],
    path = '',
    absolute = false,
    type = 'website',
    publishedTime,
    authors = [seo.author.name],
    ogImage = `${SITE_URL}${seo.images.ogImage}`,
    noIndex = false,
  } = options

  // 处理关键词
  const keywordsArray = Array.isArray(keywords) ? keywords : keywords.split(',').map(k => k.trim())
  const allKeywords = [...seo.keywords, ...keywordsArray]

  // 构建完整标题
  const fullTitle = absolute ? title : `${title} | ${seo.name} | ${seo.author.name}的博客`

  // 构建 URL
  const pageUrl = path ? `${SITE_URL}${path}` : SITE_URL

  // 构建 openGraph 配置
  const openGraph: Metadata['openGraph'] = {
    type,
    locale: seo.locale,
    url: pageUrl,
    siteName: seo.name,
    title: fullTitle,
    description,
    images: ogImage ? [{ url: ogImage, width: IMAGE.OG_IMAGE_WIDTH, height: IMAGE.OG_IMAGE_HEIGHT, alt: title }] : undefined,
  }

  // 如果是文章类型，添加文章特有属性
  if (type === 'article' && publishedTime) {
    const ogArticle = openGraph as Record<string, unknown>
    ogArticle.publishedTime = publishedTime
    ogArticle.authors = authors
  }

  return {
    title: absolute ? { absolute: fullTitle } : fullTitle,
    description,
    keywords: allKeywords,
    authors: authors.map(name => ({ name })),
    creator: seo.author.name,
    publisher: seo.author.name,
    openGraph,
    twitter: {
      card: 'summary_large_image',
      title: fullTitle,
      description,
      images: ogImage ? [ogImage] : undefined,
      creator: seo.social.twitter || undefined,
    },
    robots: {
      index: !noIndex,
      follow: !noIndex,
    },
    alternates: {
      canonical: pageUrl,
    },
  }
}
