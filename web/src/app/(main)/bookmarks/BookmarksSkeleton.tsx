import {
  PageHeaderSkeleton,
  SkeletonBlock,
  SkeletonGroup
} from '@/components/shared/Skeleton'

interface BookmarksSkeletonProps {
  count?: number
  withCover?: boolean
}

/** 收藏列表骨架：与 BookmarksClient 的收藏卡片结构一致 */
export function BookmarksSkeleton({ count = 3, withCover = true }: BookmarksSkeletonProps) {
  return (
    <SkeletonGroup label="正在加载收藏">
      <ul className="space-y-3">
        {Array.from({ length: count }).map((_, index) => (
          <li
            key={index}
            className="rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))]"
          >
            <div className="flex items-start gap-3 p-4">
              {withCover && (
                <SkeletonBlock className="h-14 w-20 shrink-0 rounded-lg" />
              )}

              <div className="min-w-0 flex-1">
                <div className="flex items-center gap-2">
                  <SkeletonBlock className="h-4 w-10 shrink-0" />
                  <SkeletonBlock className="h-4 w-2/3" />
                </div>
                <SkeletonBlock className="mt-1.5 h-4 w-full" />
                <SkeletonBlock className="mt-1.5 h-4 w-4/5" />
                <SkeletonBlock className="mt-1.5 h-3 w-20" />
              </div>

              <SkeletonBlock className="h-7 w-7 shrink-0 rounded-lg" />
            </div>
          </li>
        ))}
      </ul>
    </SkeletonGroup>
  )
}

/** 登录态恢复前的整页骨架：页头 + 类型 Tabs + 收藏列表 */
export function BookmarksPageSkeleton() {
  return (
    <>
      <PageHeaderSkeleton />
      <div className="mt-5 flex flex-wrap gap-2">
        {[0, 1, 2, 3].map(item => (
          <SkeletonBlock key={item} className="h-8 w-14 rounded-full" />
        ))}
      </div>
      <div className="mt-5">
        <BookmarksSkeleton withCover />
      </div>
    </>
  )
}
