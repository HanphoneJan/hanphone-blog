'use client'

import { createContext, useContext, type ReactNode } from 'react'

const SkeletonModeContext = createContext(false)

interface SkeletonScopeProps {
  active: boolean
  children: ReactNode
}

/** 让真实组件子树进入骨架态：布局/容器只渲染一份，叶子通过 SkeletonSlot 切换 */
export function SkeletonScope({ active, children }: SkeletonScopeProps) {
  return (
    <SkeletonModeContext.Provider value={active}>
      {children}
    </SkeletonModeContext.Provider>
  )
}

export function useSkeletonMode(): boolean {
  return useContext(SkeletonModeContext)
}

interface SkeletonSlotProps {
  fallback: ReactNode
  /** 传函数以延迟求值：骨架态不会读取尚未加载的数据 */
  children: () => ReactNode
}

/** 叶子切换点：骨架态只渲染 fallback，不执行 children() */
export function SkeletonSlot({ fallback, children }: SkeletonSlotProps) {
  const active = useContext(SkeletonModeContext)
  return <>{active ? fallback : children()}</>
}

interface ResolveLoadingStateOptions {
  loading: boolean
  hasData: boolean
  forceSkeleton?: boolean
}

/**
 * 统一 loading 判定：
 * - 强制预览或首次加载且没有数据 -> 骨架
 * - 已有数据时再次请求 -> 保留旧内容（isRefreshing），不闪骨架
 */
export function resolveLoadingState({
  loading,
  hasData,
  forceSkeleton = false
}: ResolveLoadingStateOptions): { showSkeleton: boolean; isRefreshing: boolean } {
  if (forceSkeleton) return { showSkeleton: true, isRefreshing: false }
  if (loading && !hasData) return { showSkeleton: true, isRefreshing: false }
  return { showSkeleton: false, isRefreshing: loading && hasData }
}

interface RefreshingContentProps {
  refreshing: boolean
  children: ReactNode
  className?: string
}

/** 保留旧内容等待新数据：降低透明度、禁用交互并标记 aria-busy，不替换 DOM */
export function RefreshingContent({
  refreshing,
  children,
  className = ''
}: RefreshingContentProps) {
  return (
    <div
      aria-busy={refreshing || undefined}
      className={`${className} ${
        refreshing ? 'pointer-events-none opacity-60 transition-opacity' : ''
      }`}
    >
      {children}
    </div>
  )
}
