import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

const CARD_COUNT = 10

/** 与分类管理网格卡片同构的骨架（序号徽章 + 分类图 + 两行信息） */
export default function TypesSkeleton() {
  return (
    <SkeletonGroup
      className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-3 lg:grid-cols-4 xl:grid-cols-5 gap-2"
      label="正在加载分类列表"
    >
      {Array.from({ length: CARD_COUNT }).map((_, index) => (
        <div
          key={index}
          className="bg-[rgb(var(--card))] border border-[rgb(var(--border))] rounded-lg px-3 py-2 lg:p-4"
        >
          <div className="pt-1 space-y-1">
            {/* 序号 */}
            <div className="flex items-center justify-center mb-2">
              <SkeletonBlock className="w-8 h-8 rounded-full" />
            </div>

            {/* 分类图片 */}
            <div className="w-24 h-24 rounded-lg overflow-hidden border border-[rgb(var(--border))] mb-2 flex items-center justify-center mx-auto">
              <SkeletonBlock className="h-full w-full rounded-lg" />
            </div>

            {/* 分类名称 */}
            <div className="flex items-center justify-between gap-2">
              <SkeletonBlock className="h-4 w-14 sm:h-5 sm:w-16" />
              <SkeletonBlock className="h-4 w-14 sm:h-5 sm:w-16" />
            </div>

            {/* 关联博客 */}
            <div className="flex items-center justify-between gap-2">
              <SkeletonBlock className="h-4 w-14 sm:h-5 sm:w-16" />
              <SkeletonBlock className="h-4 w-10 sm:h-5 sm:w-12" />
            </div>
          </div>
        </div>
      ))}
    </SkeletonGroup>
  )
}
