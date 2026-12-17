import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

interface ArticleRowSkeletonProps {
  count?: number
}

function ArticleRowSkeletonItem() {
  return (
    <div className="blog-card group">
      <div className="flex gap-4 p-4 rounded-xl border border-transparent">
        {/* 缩略图 */}
        <div className="relative w-40 h-28 sm:w-52 sm:h-32 md:w-64 md:h-40 flex-shrink-0 rounded-lg overflow-hidden">
          <SkeletonBlock className="absolute inset-0 rounded-none" />
        </div>

        {/* 内容区域 */}
        <div className="flex-1 min-w-0 flex flex-col justify-between py-0.5">
          <div>
            {/* 标题 */}
            <SkeletonBlock className="h-6 sm:h-7 w-3/4 mb-2" />
            {/* 描述 - 移动端隐藏，两行 */}
            <div className="hidden sm:block space-y-2">
              <SkeletonBlock className="h-4 w-full" />
              <SkeletonBlock className="h-4 w-5/6" />
            </div>
          </div>

          {/* 元信息 */}
          <div className="flex flex-col sm:flex-row sm:items-center gap-2 sm:gap-3">
            <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
              {/* 作者头像和名字 */}
              <div className="flex items-center gap-1.5">
                <SkeletonBlock className="w-4 h-4 rounded-full" />
                <SkeletonBlock className="h-3.5 w-14 sm:w-16" />
              </div>

              {/* 分隔符 - 桌面端显示 */}
              <span className="hidden sm:inline text-[rgb(var(--border))]">|</span>

              {/* 日期 */}
              <span className="flex items-center gap-1">
                <SkeletonBlock className="w-3 h-3 rounded-sm" />
                <SkeletonBlock className="hidden sm:block h-3.5 w-20" />
                <SkeletonBlock className="sm:hidden h-3.5 w-8" />
              </span>

              {/* 阅读量 */}
              <span className="flex items-center gap-1">
                <SkeletonBlock className="w-3 h-3 rounded-sm" />
                <SkeletonBlock className="h-3.5 w-8" />
              </span>
            </div>

            {/* 分类标签 */}
            <SkeletonBlock className="sm:ml-auto h-5 w-14 rounded" />
          </div>
        </div>
      </div>
    </div>
  )
}

export function ArticleRowSkeleton({ count = 6 }: ArticleRowSkeletonProps) {
  return (
    <SkeletonGroup className="space-y-2">
      {Array.from({ length: count }).map((_, index) => (
        <ArticleRowSkeletonItem key={`article-row-skeleton-${index}`} />
      ))}
    </SkeletonGroup>
  )
}

export default ArticleRowSkeleton
