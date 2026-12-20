import { SITE_URL } from '@/lib/seo-config'
import { getSiteConfig } from '@/lib/site-config-server'

// ============ 基础组件 ============

interface JsonLdProps {
  data: object
}

function JsonLd({ data }: JsonLdProps) {
  return (
    <script
      type="application/ld+json"
      dangerouslySetInnerHTML={{ __html: JSON.stringify(data) }}
    />
  )
}

// ============ 网站结构化数据 ============

export async function WebsiteJsonLd() {
  const { seo } = await getSiteConfig()
  const data = {
    '@context': 'https://schema.org',
    '@type': 'WebSite',
    name: seo.name,
    url: SITE_URL,
    description: seo.description,
    author: {
      '@type': 'Person',
      name: seo.author.name,
      url: `${SITE_URL}/personal`,
    },
    potentialAction: {
      '@type': 'SearchAction',
      target: {
        '@type': 'EntryPoint',
        urlTemplate: `${SITE_URL}/blog?search={search_term_string}`,
      },
      'query-input': 'required name=search_term_string',
    },
  }
  return <JsonLd data={data} />
}

// ============ 个人信息结构化数据 ============

export async function PersonJsonLd() {
  const { seo, profile } = await getSiteConfig()
  const data = {
    '@context': 'https://schema.org',
    '@type': 'Person',
    name: seo.author.name,
    alternateName: seo.author.alternateName,
    url: SITE_URL,
    image: `${SITE_URL}${seo.images.avatar}`,
    sameAs: [seo.social.github, seo.social.bilibili, seo.social.twitter].filter(Boolean),
    jobTitle: profile.techDirection || '全栈开发者',
    description: profile.description || '热爱技术，专注于Web开发和机器学习领域',
  }
  return <JsonLd data={data} />
}

// ============ 博客结构化数据 ============

interface BlogPostJsonLdProps {
  title: string
  description: string
  url: string
  datePublished: string
  dateModified?: string
  image?: string
  author?: string
}

export async function BlogPostJsonLd({
  title,
  description,
  url,
  datePublished,
  dateModified,
  image,
  author,
}: BlogPostJsonLdProps) {
  const { seo } = await getSiteConfig()
  const data = {
    '@context': 'https://schema.org',
    '@type': 'BlogPosting',
    headline: title,
    description,
    url,
    datePublished,
    dateModified: dateModified || datePublished,
    author: {
      '@type': 'Person',
      name: author || seo.author.name,
    },
    publisher: {
      '@type': 'Organization',
      name: seo.name,
      url: SITE_URL,
    },
    mainEntityOfPage: {
      '@type': 'WebPage',
      '@id': url,
    },
    ...(image && {
      image: {
        '@type': 'ImageObject',
        url: image,
      },
    }),
  }
  return <JsonLd data={data} />
}

// ============ 面包屑导航结构化数据 ============

interface BreadcrumbItem {
  name: string
  url: string
}

interface BreadcrumbJsonLdProps {
  items: BreadcrumbItem[]
}

export function BreadcrumbJsonLd({ items }: BreadcrumbJsonLdProps) {
  const data = {
    '@context': 'https://schema.org',
    '@type': 'BreadcrumbList',
    itemListElement: items.map((item, index) => ({
      '@type': 'ListItem',
      position: index + 1,
      name: item.name,
      item: item.url,
    })),
  }
  return <JsonLd data={data} />
}

// ============ 组织/网站发布者结构化数据 ============

export async function OrganizationJsonLd() {
  const { seo } = await getSiteConfig()
  const data = {
    '@context': 'https://schema.org',
    '@type': 'Organization',
    name: seo.name,
    url: SITE_URL,
    logo: `${SITE_URL}${seo.images.favicon}`,
    sameAs: [seo.social.github, seo.social.bilibili, seo.social.twitter].filter(Boolean),
  }
  return <JsonLd data={data} />
}
