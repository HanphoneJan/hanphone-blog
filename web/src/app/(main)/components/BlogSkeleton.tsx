/**
 * 博客列表骨架屏 - 与 BlogCard 结构同构
 */

import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

export function BlogSkeleton() {
  return (
    <div
      className="bg-[rgb(var(--card))] rounded-xl border overflow-hidden"
      style={{ borderColor: 'rgb(var(--border))' }}
    >
      <div className="flex flex-col sm:flex-row">
        {/* 图片区 */}
        <div className="sm:w-[240px] flex-shrink-0">
          <div className="relative h-[180px] sm:h-full w-full overflow-hidden">
            <SkeletonBlock className="absolute inset-0 rounded-none" />
          </div>
        </div>

        {/* 内容区 */}
        <div className="flex-1 p-5 flex flex-col">
          {/* 分类 + 阅读时间 */}
          <div className="flex items-center gap-2 mb-2">
            <SkeletonBlock className="h-5 w-14 rounded-md" />
            <SkeletonBlock className="h-4 w-16" />
          </div>

          {/* 标题 */}
          <SkeletonBlock className="h-7 w-3/4 mb-2" />

          {/* 描述 - 两行 */}
          <div className="mb-4 flex-grow space-y-2">
            <SkeletonBlock className="h-4 w-full" />
            <SkeletonBlock className="h-4 w-5/6" />
          </div>

          {/* 底部元信息 */}
          <div
            className="flex items-center justify-between pt-3"
            style={{ borderTop: '1px solid rgb(var(--border))' }}
          >
            <div className="flex items-center gap-3">
              <SkeletonBlock className="w-6 h-6 rounded-full" />
              <SkeletonBlock className="h-5 w-16" />
              <SkeletonBlock className="h-4 w-20 hidden sm:block" />
            </div>

            <div className="flex items-center gap-3">
              <SkeletonBlock className="h-4 w-10" />
              <SkeletonBlock className="h-4 w-10" />
            </div>
          </div>
        </div>
      </div>
    </div>
  )
}

interface BlogListSkeletonProps {
  count: number
}

export function BlogListSkeleton({ count }: BlogListSkeletonProps) {
  return (
    <SkeletonGroup className="space-y-4">
      {Array.from({ length: count }).map((_, index) => (
        <BlogSkeleton key={`blog-skeleton-${index}`} />
      ))}
    </SkeletonGroup>
  )
}
