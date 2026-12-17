import type { ReactNode } from 'react'

/**
 * 骨架屏基础块：带脉冲动画的占位条。
 *
 * 各页面应使用与真实内容相同的容器宽度、内边距、布局类和断点，
 * 只把文字/图片替换成 SkeletonBlock，保证加载前后结构同构。
 */
export function SkeletonBlock({ className = '' }: { className?: string }) {
  return (
    <div
      aria-hidden="true"
      className={`animate-pulse rounded bg-[rgb(var(--hover))] ${className}`}
    />
  )
}

interface SkeletonGroupProps {
  children: ReactNode
  className?: string
  label?: string
}

/** 骨架屏语义容器：读屏只播报一次“加载中”，内部占位块对读屏隐藏。 */
export function SkeletonGroup({
  children,
  className = '',
  label = '加载中'
}: SkeletonGroupProps) {
  return (
    <div role="status" aria-busy="true" aria-label={label} className={className}>
      <span className="sr-only">{label}</span>
      {children}
    </div>
  )
}

interface PageHeaderSkeletonProps {
  description?: boolean
  actions?: boolean
}

/** 与 PageShell 的 PageHeader 同构的头部骨架 */
export function PageHeaderSkeleton({
  description = true,
  actions = false
}: PageHeaderSkeletonProps) {
  return (
    <header className="flex flex-wrap items-start justify-between gap-3" aria-hidden="true">
      <div className="flex min-w-0 items-start gap-3">
        <SkeletonBlock className="h-10 w-10 shrink-0 rounded-xl" />
        <div className="min-w-0">
          <SkeletonBlock className="h-7 w-24" />
          {description ? (
            <SkeletonBlock className="mt-1 h-4 w-72 max-w-full" />
          ) : null}
        </div>
      </div>
      {actions ? <SkeletonBlock className="h-9 w-20 rounded-lg" /> : null}
    </header>
  )
}

export default SkeletonBlock
