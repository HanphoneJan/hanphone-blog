import { SkeletonBlock, SkeletonGroup, PageHeaderSkeleton } from '@/components/shared/Skeleton'

function SearchResultsList({ count = 3 }: { count?: number }) {
  return (
    <>
      <SkeletonBlock className="mb-3 h-3 w-16" />
      <ul className="space-y-3">
        {Array.from({ length: count }).map((_, index) => (
          <li
            key={index}
            className="rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-4"
          >
            <div className="flex items-center gap-2 flex-wrap">
              <SkeletonBlock className="h-4 w-10 shrink-0" />
              <SkeletonBlock className="h-5 w-2/3" />
            </div>
            <SkeletonBlock className="mt-2 h-4 w-full" />
            <SkeletonBlock className="mt-2 h-4 w-4/5" />
            <SkeletonBlock className="mt-2 h-3 w-20" />
          </li>
        ))}
      </ul>
    </>
  )
}

/** 搜索结果列表骨架：与 SearchClient 的结果卡片结构一致 */
export function SearchResultsSkeleton({ count = 3 }: { count?: number }) {
  return (
    <SkeletonGroup label="正在搜索">
      <SearchResultsList count={count} />
    </SkeletonGroup>
  )
}

/** 搜索页整页骨架：与 PageShell + PageHeader + 搜索框/筛选/结果区同构 */
export function SearchPageSkeleton() {
  return (
    <div className="relative z-10 min-h-[calc(100dvh-3.5rem)] bg-[rgb(var(--bg)/0.8)]">
      <main className="mx-auto w-full max-w-3xl px-3 py-8 sm:px-4">
        <SkeletonGroup label="正在加载搜索页">
          <PageHeaderSkeleton />

          <div className="mt-5">
            <SkeletonBlock className="h-11 w-full rounded-lg border border-[rgb(var(--border))]" />
          </div>

          <div className="mt-4 flex flex-wrap gap-2">
            {[0, 1, 2, 3, 4].map(item => (
              <SkeletonBlock key={item} className="h-8 w-14 rounded-full" />
            ))}
          </div>

          <div className="mt-6">
            <SearchResultsList />
          </div>
        </SkeletonGroup>
      </main>
    </div>
  )
}
