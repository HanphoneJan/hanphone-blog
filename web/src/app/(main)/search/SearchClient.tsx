'use client'

import { useCallback, useEffect, useState } from 'react'
import { useRouter, useSearchParams } from 'next/navigation'
import { Search as SearchIcon } from 'lucide-react'
import { buildSearchUrl, type SearchContentType, type SearchResultItem } from '@/lib/api'
import apiClient from '@/lib/utils'
import { API_CODE } from '@/lib/constants'
import { PageHeader, PageShell } from '@/components/shared/PageShell'
import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import { RefreshingContent, resolveLoadingState } from '@/components/shared/SkeletonMode'
import { SearchResultCard } from './components/SearchResultCard'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

export { splitByKeyword } from './components/SearchResultCard'

interface SearchApiResponse {
  flag: boolean
  code: number
  message: string
  data: SearchResultItem[] | null
}

interface TypeTab {
  value: SearchContentType | null
  label: string
}

const TYPE_TABS: TypeTab[] = [
  { value: null, label: '全部' },
  { value: 'BLOG', label: '博客' },
  { value: 'ESSAY', label: '随笔' },
  { value: 'PROJECT', label: '项目' },
  { value: 'DOC', label: '文档' },
]

const SEARCH_LIMIT = 50

function parseType(raw: string | null): SearchContentType | null {
  if (!raw) return null
  const upper = raw.toUpperCase()
  return TYPE_TABS.some(tab => tab.value === upper) ? (upper as SearchContentType) : null
}

export default function SearchClient() {
  const router = useRouter()
  const searchParams = useSearchParams()
  const query = searchParams.get('q')?.trim() || ''
  const selectedType = parseType(searchParams.get('type'))

  const [inputValue, setInputValue] = useState(query)
  const [results, setResults] = useState<SearchResultItem[]>([])
  const [loading, setLoading] = useState(false)
  const forceSkeleton = useSkeletonPreview()
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading: Boolean(query) && loading,
    hasData: results.length > 0,
    forceSkeleton,
  })
  const [error, setError] = useState('')
  // 点击「搜索」但关键词/类型未变化时，用这个计数强制重新请求
  const [reloadKey, setReloadKey] = useState(0)

  // URL 变化（前进/后退、Header 跳转）时同步输入框
  useEffect(() => {
    setInputValue(query)
  }, [query])

  useEffect(() => {
    if (!query) {
      setResults([])
      setLoading(false)
      setError('')
      return
    }

    let active = true
    setLoading(true)
    setError('')

    apiClient
      .get<SearchApiResponse>(buildSearchUrl(query, selectedType ?? undefined, SEARCH_LIMIT))
      .then(response => {
        if (!active) return
        const body = response.data
        if (!body.flag || body.code !== API_CODE.SUCCESS) {
          throw new Error(body.message || '搜索失败')
        }
        setResults(Array.isArray(body.data) ? body.data : [])
      })
      .catch(() => {
        if (!active) return
        setResults([])
        setError('搜索失败，请稍后重试')
      })
      .finally(() => {
        if (active) setLoading(false)
      })

    return () => {
      active = false
    }
  }, [query, selectedType, reloadKey])

  const pushQuery = useCallback(
    (nextQuery: string, nextType: SearchContentType | null) => {
      const params = new URLSearchParams()
      if (nextQuery) params.set('q', nextQuery)
      if (nextType) params.set('type', nextType)
      const target = `/search/${params.toString() ? `?${params.toString()}` : ''}`
      const current = `/search/${searchParams.toString() ? `?${searchParams.toString()}` : ''}`

      if (target === current) {
        // 地址没变（Next 会忽略同地址 push），直接重发一次请求
        if (nextQuery) setReloadKey(key => key + 1)
        return
      }
      router.push(target)
    },
    [router, searchParams]
  )

  const handleSubmit = (event: React.FormEvent) => {
    event.preventDefault()
    pushQuery(inputValue.trim(), selectedType)
  }

  const handleTabChange = (type: SearchContentType | null) => {
    if (type === selectedType) return
    pushQuery(query, type)
  }

  return (
    <PageShell>
      <PageHeader
        icon={SearchIcon}
        title="搜索"
        description={`在博客、随笔、项目与文档中查找内容，最多显示 ${SEARCH_LIMIT} 条结果。`}
      />

      {/* 搜索框 */}
      <form onSubmit={handleSubmit} className="mt-5">
        <div className="relative flex items-center">
          <SearchIcon className="absolute left-3 w-4 h-4 text-[rgb(var(--text-muted))] pointer-events-none" />
          <input
            type="search"
            value={inputValue}
            onChange={event => setInputValue(event.target.value)}
            placeholder="输入关键词后回车搜索..."
            autoFocus
            className="w-full px-4 py-2.5 pl-9 rounded-lg text-[rgb(var(--text))] placeholder-[rgb(var(--text-muted))] bg-[rgb(var(--card))] border border-[rgb(var(--border))] focus:outline-none focus:ring-2 focus:ring-[rgb(var(--primary))]"
          />
        </div>
      </form>

      {/* 类型切换 */}
      <div className="mt-4 flex flex-wrap gap-2">
        {TYPE_TABS.map(tab => {
          const active = tab.value === selectedType
          return (
            <button
              key={tab.value ?? 'ALL'}
              type="button"
              onClick={() => handleTabChange(tab.value)}
              aria-pressed={active}
              className={`px-3 py-1.5 text-sm rounded-full border transition-none ${
                active
                  ? 'bg-[rgb(var(--primary))] border-[rgb(var(--primary))] text-white'
                  : 'bg-[rgb(var(--card))] border-[rgb(var(--border))] text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))] hover:text-[rgb(var(--text))]'
              }`}
            >
              {tab.label}
            </button>
          )
        })}
      </div>

      {/* 结果区 */}
      <div className="mt-6">
        {!query && !forceSkeleton && (
          <p className="py-10 text-center text-sm text-[rgb(var(--text-muted))]">
            输入关键词开始搜索
          </p>
        )}

        {showSkeleton && (
          <SkeletonGroup label="正在搜索">
            <SkeletonBlock className="mb-3 h-3 w-16" />
            <ul className="space-y-3">
              {Array.from({ length: 3 }).map((_, index) => (
                <SearchResultCard key={`search-skeleton-${index}`} skeleton />
              ))}
            </ul>
          </SkeletonGroup>
        )}

        {query && !showSkeleton && error && (
          <div className="py-10 text-center">
            <p className="text-sm text-[rgb(var(--danger))]">{error}</p>
            <button
              type="button"
              onClick={() => setReloadKey(key => key + 1)}
              className="mt-3 px-3 py-1.5 text-sm rounded-lg border border-[rgb(var(--border))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))]"
            >
              重试
            </button>
          </div>
        )}

        {query && !showSkeleton && !error && results.length === 0 && (
          <p className="py-10 text-center text-sm text-[rgb(var(--text-muted))]">
            没有找到与「{query}」相关的内容
          </p>
        )}

        {query && !showSkeleton && !error && results.length > 0 && (
          <RefreshingContent refreshing={isRefreshing}>
            <p className="mb-3 text-xs text-[rgb(var(--text-muted))]">
              共 {results.length} 条结果
            </p>
            <ul className="space-y-3">
              {results.map(result => (
                <SearchResultCard
                  key={`${result.contentType}-${result.id}`}
                  result={result}
                  query={query}
                />
              ))}
            </ul>
          </RefreshingContent>
        )}
      </div>
    </PageShell>
  )
}
