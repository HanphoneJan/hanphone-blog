import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

/** Stars 管理仓库卡片骨架：与真实卡片（标题行/描述/标签编辑区）同构 */
export default function StarsSkeleton() {
  return (
    <SkeletonGroup className="space-y-3" label="仓库列表加载中">
      {[0, 1, 2, 3, 4].map(item => (
        <div
          key={item}
          className="rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-3"
        >
          <div className="flex flex-wrap items-start justify-between gap-2">
            <div className="min-w-0 flex-1">
              <div className="flex flex-wrap items-center gap-2">
                <SkeletonBlock className="h-4 w-44 max-w-full" />
                <SkeletonBlock className="h-5 w-14 rounded" />
                <SkeletonBlock className="h-3 w-12" />
              </div>
              <div className="mt-1 space-y-1.5">
                <SkeletonBlock className="h-3 w-full max-w-xl" />
                <SkeletonBlock className="h-3 w-2/3 max-w-md" />
              </div>
            </div>
            <SkeletonBlock className="h-6 w-16 rounded-md shrink-0" />
          </div>

          <div className="mt-2 flex flex-wrap items-center gap-1.5">
            <SkeletonBlock className="h-5 w-16 rounded-full" />
            <SkeletonBlock className="h-5 w-20 rounded-full" />
            <SkeletonBlock className="h-5 w-14 rounded-full" />
            <SkeletonBlock className="h-6 w-32 rounded-md" />
            <SkeletonBlock className="h-6 w-6 rounded-md" />
          </div>
        </div>
      ))}
    </SkeletonGroup>
  )
}
