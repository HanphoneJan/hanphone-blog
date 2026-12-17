'use client'

import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

const CARD_CLASS =
  'project-card bg-[rgb(var(--card))] rounded-xl shadow-sm overflow-hidden border border-[rgb(var(--border))]'

/** 大卡片骨架（完整项目）：与 ProjectClient 的大卡片布局同构 */
export function ProjectLargeSkeleton() {
  return (
    <div className={CARD_CLASS}>
      <div className="grid grid-cols-1 md:grid-cols-2">
        <div className="relative h-40 md:h-48 overflow-hidden">
          <SkeletonBlock className="absolute inset-0 rounded-none" />
        </div>
        <div className="p-4 md:p-5">
          <div className="text-lg font-bold mb-2 line-clamp-2 space-y-2">
            <SkeletonBlock className="h-5 w-3/4" />
            <SkeletonBlock className="h-5 w-1/2" />
          </div>
          <div className="text-sm mb-3 line-clamp-2 space-y-1.5">
            <SkeletonBlock className="h-4 w-full" />
            <SkeletonBlock className="h-4 w-2/3" />
          </div>
          <div className="flex flex-wrap gap-1.5">
            {['w-12', 'w-16', 'w-10'].map((width, index) => (
              <span
                key={index}
                className="inline-flex rounded border border-[rgb(var(--border))] px-2 py-1 text-xs"
              >
                <SkeletonBlock className={`h-4 ${width}`} />
              </span>
            ))}
          </div>
        </div>
      </div>
    </div>
  )
}

/** 小卡片骨架（工具箱/小游戏/小练习）：与 ProjectClient 的小卡片布局同构 */
export function ProjectSmallSkeleton() {
  return (
    <div className={CARD_CLASS}>
      <div className="relative h-40 overflow-hidden">
        <SkeletonBlock className="absolute inset-0 rounded-none" />
      </div>
      <div className="p-3">
        <div className="text-base font-semibold mb-1.5">
          <SkeletonBlock className="h-5 w-3/4" />
        </div>
        <div className="text-xs mb-2.5 space-y-1.5">
          <SkeletonBlock className="h-3 w-full" />
          <SkeletonBlock className="h-3 w-2/3" />
        </div>
        <div className="flex flex-wrap gap-1">
          {['w-8', 'w-11'].map((width, index) => (
            <span
              key={index}
              className="inline-flex rounded border border-[rgb(var(--border))] px-1.5 py-0.5 text-xs"
            >
              <SkeletonBlock className={`h-4 ${width}`} />
            </span>
          ))}
        </div>
      </div>
    </div>
  )
}

interface ProjectSkeletonProps {
  largeCount?: number
  smallCount?: number
  showLarge?: boolean
  showSmall?: boolean
  className?: string
}

/**
 * 项目列表骨架：大卡片按 space-y-4 纵向排列，小卡片按四列网格排列，
 * 与 ProjectClient 实际内容容器保持一致。
 */
export function ProjectSkeleton({
  largeCount = 3,
  smallCount = 4,
  showLarge = true,
  showSmall = true,
  className = ''
}: ProjectSkeletonProps) {
  const largeItems = showLarge ? largeCount : 0
  const smallItems = showSmall ? smallCount : 0
  if (largeItems === 0 && smallItems === 0) return null

  return (
    <SkeletonGroup className={`space-y-4 ${className}`} label="正在加载项目">
      {Array.from({ length: largeItems }).map((_, index) => (
        <ProjectLargeSkeleton key={`large-${index}`} />
      ))}
      {smallItems > 0 && (
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
          {Array.from({ length: smallItems }).map((_, index) => (
            <ProjectSmallSkeleton key={`small-${index}`} />
          ))}
        </div>
      )}
    </SkeletonGroup>
  )
}

export default ProjectSkeleton
