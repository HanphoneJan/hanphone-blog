import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

/** 评论管理列表骨架：与真实评论卡片（头像 + 头部 + 博客行 + 正文）同构 */
export default function CommentsSkeleton() {
  return (
    <SkeletonGroup className="space-y-3" label="评论加载中">
      {[0, 1, 2, 3, 4].map(item => (
        <div
          key={item}
          className="bg-[rgb(var(--card))]/60 border border-[rgb(var(--border))] rounded-lg p-3"
        >
          <div className="flex gap-3">
            {/* 头像 */}
            <div className="shrink-0">
              <SkeletonBlock className="w-9 h-9 rounded-full" />
            </div>

            {/* 评论内容 */}
            <div className="flex-1 min-w-0">
              {/* 评论头部信息 */}
              <div className="flex flex-wrap items-start justify-between gap-x-2 gap-y-1 mb-1">
                <div className="flex flex-wrap items-center gap-x-2 gap-y-1">
                  <SkeletonBlock className="h-4 w-20" />
                  <SkeletonBlock className="h-3 w-32" />
                </div>
                <SkeletonBlock className="h-6 w-12 rounded ml-2" />
              </div>

              {/* 博客信息 */}
              <div className="mb-1 flex items-center">
                <SkeletonBlock className="h-3 w-48 max-w-[70%]" />
              </div>

              {/* 评论内容 */}
              <div className="mb-1 space-y-1.5">
                <SkeletonBlock className="h-4 w-full" />
                <SkeletonBlock className="h-4 w-4/5" />
              </div>
            </div>
          </div>
        </div>
      ))}
    </SkeletonGroup>
  )
}
