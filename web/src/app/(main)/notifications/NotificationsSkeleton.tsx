import {
  PageHeaderSkeleton,
  SkeletonBlock,
  SkeletonGroup
} from '@/components/shared/Skeleton'

/** 通知列表骨架：与 NotificationsClient 的通知卡片结构一致 */
export function NotificationsSkeleton({ count = 4 }: { count?: number }) {
  return (
    <SkeletonGroup label="正在加载通知">
      <ul className="space-y-3">
        {Array.from({ length: count }).map((_, index) => (
          <li
            key={index}
            className="flex items-start gap-3 rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-4"
          >
            <SkeletonBlock className="h-10 w-10 shrink-0 rounded-full" />

            <div className="min-w-0 flex-1">
              <div className="flex flex-wrap items-center gap-2">
                <SkeletonBlock className="h-4 w-12" />
                <SkeletonBlock className="h-4 w-16" />
                <SkeletonBlock className="h-3 w-20" />
                <SkeletonBlock className="h-1.5 w-1.5 shrink-0 rounded-full" />
                <SkeletonBlock className="ml-auto h-3 w-12" />
              </div>

              <SkeletonBlock className="mt-2 h-4 w-full" />
              <SkeletonBlock className="mt-1.5 h-4 w-3/4" />

              <SkeletonBlock className="mt-1.5 h-3 w-28" />
            </div>
          </li>
        ))}
      </ul>
    </SkeletonGroup>
  )
}

/** 登录态恢复前的整页骨架：页头 + 筛选 Tabs + 通知列表 */
export function NotificationsPageSkeleton() {
  return (
    <>
      <PageHeaderSkeleton actions />
      <div className="mt-5 flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap gap-2">
          <SkeletonBlock className="h-8 w-12 rounded-full" />
          <SkeletonBlock className="h-8 w-20 rounded-full" />
        </div>
      </div>
      <div className="mt-5">
        <NotificationsSkeleton />
      </div>
    </>
  )
}
