import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import { ArticleRow } from './components/ArticleRow'

/** 与 BlogListClient 的三栏布局同构的路由级骨架 */
export default function BlogLoading() {
  return (
    <div className="min-h-screen flex flex-col z-1 bg-[rgb(var(--bg)/0.8)] text-[rgb(var(--text))]">
      <main className="blog-main-prose flex-1 flex flex-col min-h-0 w-full bg-[rgb(var(--bg)/0.8)] px-4 sm:px-6 lg:px-8 py-6 relative z-10 page-blog">
        <SkeletonGroup
          label="博客列表加载中"
          className="grid grid-cols-1 lg:grid-cols-[220px_1fr_240px] gap-6 h-full lg:h-[calc(100vh-56px)]"
        >
          {/* 左侧分类目录 */}
          <aside className="hidden lg:block shrink-0 lg:overflow-y-auto lg:blog-page-scrollbar pr-2">
            <div className="blog-nav-sidebar space-y-2">
              <div className="flex items-center gap-2 mb-4 px-1">
                <SkeletonBlock className="h-5 w-5" />
                <SkeletonBlock className="h-5 w-20" />
              </div>
              {[0, 1, 2, 3, 4, 5].map(item => (
                <div key={item} className="flex items-center gap-2 px-3 py-2">
                  <SkeletonBlock className="h-4 w-4 shrink-0" />
                  <SkeletonBlock className="h-4 flex-1 max-w-[140px]" />
                </div>
              ))}
            </div>
          </aside>

          {/* 中间列表 */}
          <div className="min-w-0 lg:overflow-y-auto lg:blog-page-scrollbar lg:px-2">
            <div className="flex items-center justify-between mb-6">
              <SkeletonBlock className="h-6 w-28" />
              <SkeletonBlock className="h-4 w-14" />
            </div>
            <div className="space-y-2">
              {Array.from({ length: 6 }).map((_, index) => (
                <ArticleRow key={`article-row-skeleton-${index}`} skeleton />
              ))}
            </div>
          </div>

          {/* 右侧筛选面板 */}
          <aside className="hidden lg:block shrink-0 lg:overflow-y-auto lg:blog-page-scrollbar pl-2">
            <div className="blog-filter-sidebar space-y-5">
              <div>
                <SkeletonBlock className="mb-3 h-4 w-24" />
                <div className="grid grid-cols-2 gap-1.5">
                  {[0, 1, 2, 3, 4].map(item => (
                    <SkeletonBlock key={item} className="h-7 rounded-lg" />
                  ))}
                </div>
              </div>
              <div>
                <SkeletonBlock className="mb-3 h-4 w-24" />
                <div className="space-y-1">
                  {[0, 1, 2, 3].map(item => (
                    <SkeletonBlock key={item} className="h-7 rounded-lg" />
                  ))}
                </div>
              </div>
              <div>
                <SkeletonBlock className="mb-3 h-4 w-20" />
                <div className="flex flex-wrap gap-2">
                  {[0, 1, 2, 3, 4, 5].map(item => (
                    <SkeletonBlock key={item} className="h-6 w-14 rounded-lg" />
                  ))}
                </div>
              </div>
            </div>
          </aside>
        </SkeletonGroup>
      </main>
    </div>
  )
}
