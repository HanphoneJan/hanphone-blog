import { ENDPOINTS } from '@/lib/api'
import {  PAGINATION , API_CODE } from '@/lib/constants'
import { SITE_URL } from '@/lib/seo-config'
import { getSiteConfig } from '@/lib/site-config-server'
import BlogListClient from './BlogListClient'
import type { Blog, Type, Tag, PageInfo, BlogArchive } from './types'

export const revalidate = 300

// 获取归档数据（服务端）
async function fetchArchives(): Promise<BlogArchive> {
  try {
    const res = await fetch(`${ENDPOINTS.ARCHIVE_BLOGS}`, {})
    const data = await res.json()
    if (data.code === API_CODE.SUCCESS && data.data) {
      return data.data
    }
    return {}
  } catch (error) {
    console.error('Failed to fetch archives:', error)
    return {}
  }
}

// 获取博客列表（服务端）
async function fetchBlogs(): Promise<{ blogs: Blog[]; pageInfo: PageInfo }> {
  try {
    const res = await fetch(
      `${ENDPOINTS.BLOGS}?pagenum=1&pagesize=${PAGINATION.BLOG_PAGE_SIZE}`,
      {}
    )
    const data = await res.json()

    if (data.code === API_CODE.SUCCESS && data.data) {
      return {
        blogs: data.data.content || [],
        pageInfo: {
          current: data.data.number + 1,
          size: data.data.size,
          total: data.data.totalElements,
          totalPages: data.data.totalPages
        }
      }
    }
    return { blogs: [], pageInfo: { current: 1, size: PAGINATION.BLOG_PAGE_SIZE, total: 0, totalPages: 0 } }
  } catch (error) {
    console.error('Failed to fetch blogs:', error)
    return { blogs: [], pageInfo: { current: 1, size: PAGINATION.BLOG_PAGE_SIZE, total: 0, totalPages: 0 } }
  }
}

// 获取推荐博客列表（服务端）
async function fetchRecommendBlogs(): Promise<Blog[]> {
  try {
    const res = await fetch(ENDPOINTS.RECOMMEND_BLOG_LIST, {})
    const data = await res.json()
    if (data.code === API_CODE.SUCCESS && data.data) {
      return data.data || []
    }
    return []
  } catch (error) {
    console.error('Failed to fetch recommend blogs:', error)
    return []
  }
}

// 获取分类列表（服务端）
async function fetchTypes(): Promise<Type[]> {
  try {
    const res = await fetch(ENDPOINTS.TYPE_LIST, {})
    const data = await res.json()
    return data.code === API_CODE.SUCCESS ? data.data || [] : []
  } catch (error) {
    console.error('Failed to fetch types:', error)
    return []
  }
}

// 获取标签列表（服务端）
async function fetchTags(): Promise<Tag[]> {
  try {
    // 尝试获取带文章数量的标签列表
    const res = await fetch(ENDPOINTS.FULL_TAG_LIST, {})
    const data = await res.json()
    if (data.code === API_CODE.SUCCESS && data.data) {
      return data.data.map((tag: { id: number; name: string; blogNumber?: number }) => ({
        id: tag.id,
        name: tag.name,
        blogCount: tag.blogNumber || 0
      }))
    }
    return []
  } catch (error) {
    console.error('Failed to fetch tags:', error)
    return []
  }
}

// 服务端组件
export default async function BlogListPage() {
  const [{ blogs, pageInfo }, recommendBlogs, types, tags, archives, siteConfig] = await Promise.all([
    fetchBlogs(),
    fetchRecommendBlogs(),
    fetchTypes(),
    fetchTags(),
    fetchArchives(),
    getSiteConfig()
  ])
  const seo = siteConfig.seo

  // 结构化数据 - CollectionPage
  const jsonLd = {
    "@context": "https://schema.org",
    "@type": "CollectionPage",
    "name": "博客",
    "description": `浏览${seo.author.name}的个人博客，涵盖技术、生活、思考等多个领域的原创内容。`,
    "url": `${SITE_URL}/blog`,
    "isPartOf": {
      "@type": "WebSite",
      "name": seo.name,
      "url": SITE_URL
    },
    "numberOfItems": pageInfo.total,
    "itemListElement": blogs.slice(0, 10).map((blog, index) => ({
      "@type": "ListItem",
      "position": index + 1,
      "url": `${SITE_URL}/blog/${blog.id}`,
      "name": blog.title
    }))
  }

  return (
    <>
      <script
        type="application/ld+json"
        dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd) }}
      />
      <BlogListClient
        initialBlogs={blogs}
        initialRecommendBlogs={recommendBlogs}
        initialTypes={types}
        initialPageInfo={pageInfo}
        initialTags={tags}
        initialArchives={archives}
      />
    </>
  )
}

