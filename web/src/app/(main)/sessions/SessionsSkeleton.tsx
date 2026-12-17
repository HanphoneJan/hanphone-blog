import {
  PageHeaderSkeleton,
  SkeletonBlock,
  SkeletonGroup
} from '@/components/shared/Skeleton'

/** 登录设备骨架：与 SessionsClient 的有效会话卡片结构一致 */
export function SessionsSkeleton({ count = 2 }: { count?: number }) {
  return (
    <SkeletonGroup label="正在加载登录设备">
      <ul className="space-y-3">
        {Array.from({ length: count }).map((_, index) => (
          <li
            key={index}
            className="rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-4"
          >
            <div className="flex items-start justify-between gap-4">
              <div className="min-w-0 flex-1">
                <div className="flex flex-wrap items-center gap-2">
                  <SkeletonBlock className="h-7 w-7 shrink-0 rounded-lg" />
                  <SkeletonBlock className="h-5 w-32" />
                  <SkeletonBlock className="h-4 w-16" />
                </div>

                <SkeletonBlock className="mt-2 h-3 w-48" />
                <SkeletonBlock className="mt-0.5 h-3 w-36" />
                <SkeletonBlock className="mt-1 h-3 w-full" />
              </div>

              <SkeletonBlock className="h-9 w-16 shrink-0 rounded-lg border border-[rgb(var(--border))]" />
            </div>
          </li>
        ))}
      </ul>
    </SkeletonGroup>
  )
}

/** 登录态恢复前的整页骨架：页头 + 刷新按钮 + 设备列表 */
export function SessionsPageSkeleton() {
  return (
    <>
      <PageHeaderSkeleton actions />
      <div className="mt-5">
        <SessionsSkeleton />
      </div>
    </>
  )
}
