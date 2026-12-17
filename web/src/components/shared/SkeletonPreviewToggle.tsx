'use client'

import { setSkeletonPreview, useSkeletonPreview } from '@/lib/skeletonPreview'

/** 仅开发环境渲染的骨架屏预览开关（生产构建恒返回 null） */
export function SkeletonPreviewToggle() {
  const enabled = useSkeletonPreview()

  if (process.env.NODE_ENV === 'production') return null

  return (
    <button
      type="button"
      onClick={() => setSkeletonPreview(!enabled)}
      title="开发环境：强制显示当前页面骨架屏（也可在 URL 加 ?skeleton=1）"
      className="fixed bottom-4 left-4 z-[9998] inline-flex items-center gap-1.5 rounded-full border border-dashed border-[rgb(var(--primary))] bg-[rgb(var(--card))] px-3 py-1.5 text-xs font-medium text-[rgb(var(--text))] opacity-80 shadow-sm transition-opacity hover:opacity-100"
    >
      <span aria-hidden="true">{enabled ? '●' : '○'}</span>
      骨架预览：{enabled ? '开' : '关'}
    </button>
  )
}

export default SkeletonPreviewToggle
