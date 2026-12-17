'use client'

import { SkeletonBlock } from '@/components/shared/Skeleton'

/**
 * 随笔骨架屏：容器/内边距/文字行高与 EssayCard 保持一致，
 * 避免加载完成时卡片高度和布局发生明显跳动。
 * 用响应式类而不是 JS 传入 isMobile，路由级 loading fallback 在服务端也能匹配移动端。
 */
export function EssaySkeleton() {
  return (
    <div className="w-full bg-[rgb(var(--bg)/0.85)] backdrop-blur-sm overflow-hidden">
      <div className="px-4 py-2 md:px-6">
        {/* 用户信息：40px 头像 + 昵称/时间 */}
        <div className="flex items-center mb-4">
          <SkeletonBlock className="w-10 h-10 rounded-full shrink-0" />
          <div className="ml-3 flex-1">
            <div className="flex flex-wrap items-center justify-between">
              <SkeletonBlock className="h-4 w-20" />
              <SkeletonBlock className="h-3.5 w-16 ml-2" />
            </div>
          </div>
        </div>

        {/* 内容区域：标题（可选） + 正文行 */}
        <div className="mb-4 overflow-hidden">
          <div className="text-xl font-semibold mb-3">
            <SkeletonBlock className="h-6 w-3/5" />
          </div>
          <div className="text-[rgb(var(--muted-foreground))] leading-relaxed space-y-2">
            <SkeletonBlock className="h-4 w-full" />
            <SkeletonBlock className="h-4 w-full" />
            <SkeletonBlock className="h-4 w-2/3" />
          </div>
        </div>

        {/* 媒体区：FileGallery 仅在随笔带附件时渲染且高度随媒体比例变化，
            骨架不预设固定网格，避免凭空拉高卡片。 */}

        {/* 互动区域：左侧点赞/收藏，右侧评论 */}
        <div className="flex justify-between items-center pt-1 pb-2 md:pt-2 md:pb-0 md:mb-2">
          <div className="flex items-center gap-1">
            <SkeletonBlock className="h-8 w-14 rounded-full" />
            <SkeletonBlock className="h-8 w-10 rounded-full" />
          </div>
          <SkeletonBlock className="h-8 w-14 rounded-full" />
        </div>

        {/* 评论输入框：表情按钮 + 圆角输入框 + 发布按钮 */}
        <div className="flex items-center gap-2 mb-2">
          <SkeletonBlock className="h-5 w-5 shrink-0" />
          <SkeletonBlock className="flex-1 h-9 rounded-full" />
          <SkeletonBlock className="shrink-0 h-8 w-14 rounded-full" />
        </div>

        {/* 评论列表：不预设完整评论，最多一行紧凑占位 */}
        <div className="px-3 py-1.5">
          <div className="flex items-center gap-2">
            <SkeletonBlock className="h-4 w-12 shrink-0" />
            <SkeletonBlock className="h-4 flex-1" />
          </div>
        </div>
      </div>
    </div>
  )
}

export default EssaySkeleton
