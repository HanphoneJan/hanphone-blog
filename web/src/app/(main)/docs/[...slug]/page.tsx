import { notFound, permanentRedirect } from 'next/navigation'
import { createMetadata } from '@/lib/seo-config'
import { buildDocPrettyPath, docPrettySegments, getDocBySlug } from '../lib/docLoader'
import type { DocMeta } from '../lib/docLoader'
import DocDetailClient from './components/DocDetailClient'

const API_BASE_URL = process.env.NEXT_PUBLIC_API_BASE_URL || 'http://localhost:8090/api'

interface BackendDoc {
  id: number
  docId: string
  title: string
  description: string
  filename: string
  fileType: string
  docNamespace: string
  recommend: boolean
  viewCount: number
  createTime: string
}

async function getDocsFromBackend(): Promise<DocMeta[]> {
  try {
    const res = await fetch(`${API_BASE_URL}/docs`, {
      next: { revalidate: 300 },
    })
    if (!res.ok) return []
    const result = await res.json()
    // 支持分页（result.data.content）和非分页（result.data）两种返回格式
    if (result.flag && Array.isArray(result.data?.content || result.data)) {
      const docs = result.data?.content || result.data
      return (docs as BackendDoc[]).map((d) => {
        const folderPath = d.docNamespace?.replace('blog/docs/', '').replace('blog/docs', '') || ''
        const fullFilename = folderPath ? `${folderPath}/${d.filename}` : d.filename
        return {
          id: d.docId || String(d.id),
          docId: d.docId,
          title: d.title,
          description: d.description || '',
          filename: fullFilename,
          type: d.fileType || '',
          recommend: d.recommend,
          viewCount: d.viewCount,
          createTime: d.createTime ? d.createTime.split('T')[0] : '',
          docNamespace: d.docNamespace,
        }
      })
    }
    return []
  } catch {
    return []
  }
}

interface DocPageProps {
  params: Promise<{ slug: string[] }>
}

/**
 * ISR：与列表页一致（5 分钟）。原因同 `(main)/blog/[id]/page.tsx`：
 * 只有 generateStaticParams、没有 revalidate 时，页面会被当成构建期快照
 * （`s-maxage=31536000`），后端改了正文/文档也永远不更新。
 * 该页 fetch 上的 `next: { revalidate: 300 }` 在「非 ISR 页面」里是不起作用的，必须配这里。
 */
// 必须是字面量：Next 对 route segment config 做静态分析，三元表达式会直接让构建失败
// （实测报 `Invalid segment configuration export detected`）。
export const revalidate = 300

// 构建期预生成可读路径（/docs/寒枫的作品集/《风》/）；新增文档由 ISR 按需生成
export async function generateStaticParams() {
  const docs = await getDocsFromBackend()
  return docs.map((d) => ({ slug: docPrettySegments(d) }))
}

export async function generateMetadata({ params }: DocPageProps) {
  const { slug } = await params
  const docData = await getDocBySlug(slug)

  if (!docData) {
    return createMetadata(
      '文件未找到',
      '抱歉，您访问的文件不存在或已被删除。',
      { noIndex: true }
    )
  }

  const docMeta = docData.meta
  return createMetadata(
    docMeta.title,
    docMeta.description,
    {
      path: buildDocPrettyPath(docMeta),
      type: 'article',
      publishedTime: docMeta.createTime
    }
  )
}

export default async function DocPage({ params }: DocPageProps) {
  const { slug } = await params
  const docList = await getDocsFromBackend()
  const docData = await getDocBySlug(slug)

  if (!docData) {
    notFound()
  }

  // 旧链接（docId / 旧的编码文件名 / 单段文件名）统一 308 到可读路径
  const canonicalSegments = docPrettySegments(docData.meta)
  let incoming = slug.map((segment) => {
    try {
      return decodeURIComponent(segment)
    } catch {
      return segment
    }
  })
  if (incoming.length === 1 && incoming[0].includes('/')) {
    incoming = incoming[0].split('/').filter(Boolean)
  }
  const canonicalPath = buildDocPrettyPath(docData.meta)
  if (`/docs/${incoming.map(encodeURIComponent).join('/')}/` !== canonicalPath) {
    permanentRedirect(canonicalPath)
  }

  return (
    <DocDetailClient
      docId={docData.meta.docId || String(docData.meta.id)}
      docList={docList}
      initialDoc={docData}
    />
  )
}
