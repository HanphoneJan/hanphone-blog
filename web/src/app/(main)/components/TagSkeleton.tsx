/**
 * 标签骨架屏 - 与 Sidebar 热门标签 / TagFilter 标签的结构和尺寸对齐
 */

import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

interface TagSkeletonProps {
  /** Sidebar 使用 rounded-lg px-3 py-1.5；TagFilter 使用 rounded-full px-2.5 py-1.5 */
  rounded?: boolean
}

export function TagSkeleton({ rounded = false }: TagSkeletonProps) {
  return (
    <span
      className={`inline-flex items-center border border-[rgb(var(--border))] bg-[rgb(var(--muted))] ${
        rounded ? 'px-3 py-1.5 rounded-lg' : 'px-2.5 py-1.5 rounded-full'
      }`}
    >
      <SkeletonBlock className="h-4 w-12" />
      <SkeletonBlock className="ml-1 h-4 w-4 rounded-full" />
    </span>
  )
}

interface TagSkeletonListProps {
  count: number
  rounded?: boolean
}

export function TagSkeletonList({ count, rounded = false }: TagSkeletonListProps) {
  return (
    <SkeletonGroup className="flex flex-wrap gap-2" label="正在加载标签">
      {Array.from({ length: count }).map((_, index) => (
        <TagSkeleton key={`tag-skeleton-${index}`} rounded={rounded} />
      ))}
    </SkeletonGroup>
  )
}
