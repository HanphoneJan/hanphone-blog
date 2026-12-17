'use client'

import { useEffect, useState } from 'react'

const STORAGE_KEY = 'hanphone-skeleton-preview'
const CHANGE_EVENT = 'hanphone:skeleton-preview-change'
const DEV_ENABLED = process.env.NODE_ENV !== 'production'

/**
 * 开发环境骨架屏强制预览。
 *
 * 开启方式（仅开发环境）：
 * - 任意页面加 `?skeleton=1`；
 * - 或点击页面左下角「骨架预览」开关（状态存 localStorage，跨页面保持）。
 * 生产构建里恒为 false，相关分支不会触发。
 */
export function readSkeletonPreview(): boolean {
  if (!DEV_ENABLED || typeof window === 'undefined') return false

  const query = new URLSearchParams(window.location.search).get('skeleton')
  if (query === '1') return true
  if (query === '0') return false

  try {
    return window.localStorage.getItem(STORAGE_KEY) === '1'
  } catch {
    return false
  }
}

export function setSkeletonPreview(enabled: boolean): void {
  if (!DEV_ENABLED || typeof window === 'undefined') return

  try {
    if (enabled) {
      window.localStorage.setItem(STORAGE_KEY, '1')
    } else {
      window.localStorage.removeItem(STORAGE_KEY)
    }
  } catch {
    // localStorage 不可用时仍允许通过 URL 参数预览
  }

  const url = new URL(window.location.href)
  if (url.searchParams.has('skeleton')) {
    if (enabled) {
      url.searchParams.set('skeleton', '1')
    } else {
      url.searchParams.delete('skeleton')
    }
    window.history.replaceState(
      {},
      '',
      `${url.pathname}${url.search}${url.hash}`
    )
  }

  window.dispatchEvent(new Event(CHANGE_EVENT))
}

/** 页面读取它来把加载态强制为 true：`const showSkeleton = forceSkeleton || loading` */
export function useSkeletonPreview(): boolean {
  const [enabled, setEnabled] = useState(false)

  useEffect(() => {
    if (!DEV_ENABLED) return
    const sync = () => setEnabled(readSkeletonPreview())
    sync()
    window.addEventListener(CHANGE_EVENT, sync)
    window.addEventListener('storage', sync)
    window.addEventListener('popstate', sync)
    return () => {
      window.removeEventListener(CHANGE_EVENT, sync)
      window.removeEventListener('storage', sync)
      window.removeEventListener('popstate', sync)
    }
  }, [])

  return enabled
}
