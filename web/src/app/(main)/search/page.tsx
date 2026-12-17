import type { Metadata } from 'next'
import { Suspense } from 'react'
import SearchClient from './SearchClient'
import { SearchPageSkeleton } from './SearchSkeleton'

export const metadata: Metadata = {
  title: '搜索',
  // 搜索结果页不进索引，避免站内搜索结果污染 SEO
  robots: {
    index: false,
    follow: false,
  },
}

// useSearchParams 需要 Suspense 边界（预渲染时服务端先渲染 fallback）
export default function SearchPage() {
  return (
    <Suspense fallback={<SearchPageSkeleton />}>
      <SearchClient />
    </Suspense>
  )
}
