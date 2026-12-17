'use client'

import { Edit3, Trash2, Star, StarOff, Eye, EyeOff, Loader2, FileImage, FileVideo, FileText } from 'lucide-react'
import type { Essay } from '../types'
import { formatDate, countFilesByType } from '../utils'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonSlot } from '@/components/shared/SkeletonMode'

interface EssayCardProps {
  essay?: Essay
  index: number
  isMobile: boolean
  skeleton?: boolean
  updateRecommendLoading: number | null
  updatePublishedLoading: number | null
  onToggleRecommend: (essay: Essay) => void
  onTogglePublished: (essay: Essay) => void
  onEdit: (essay: Essay) => void
  onDelete: (id: number) => void
}

export function EssayCard({
  essay,
  index,
  isMobile,
  skeleton = false,
  updateRecommendLoading,
  updatePublishedLoading,
  onToggleRecommend,
  onTogglePublished,
  onEdit,
  onDelete
}: EssayCardProps) {
  // 渲染文件统计
  const renderFileStats = (fileCounts: ReturnType<typeof countFilesByType>) => (
    <>
      {fileCounts.images > 0 && (
        <span className="flex items-center mr-2">
          <FileImage className="h-3.5 w-3.5 mr-1 text-blue-500" />
          图片: {fileCounts.images}
        </span>
      )}
      {fileCounts.videos > 0 && (
        <span className="flex items-center mr-2">
          <FileVideo className="h-3.5 w-3.5 mr-1 text-green-500" />
          视频: {fileCounts.videos}
        </span>
      )}
      {fileCounts.texts > 0 && (
        <span className="flex items-center">
          <FileText className="h-3.5 w-3.5 mr-1 text-yellow-500" />
          文档: {fileCounts.texts}
        </span>
      )}
    </>
  )

  // 渲染操作按钮
  const renderActions = (currentEssay: Essay) => (
    <>
      <button
        onClick={() => onTogglePublished(currentEssay)}
        disabled={updatePublishedLoading === currentEssay.id}
        className={`p-1.5 rounded-full transition-colors ${
          currentEssay.published
            ? 'bg-green-100/60 text-green-600 hover:bg-green-100/80'
            : 'bg-[rgb(var(--hover))]/60 text-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))]/80'
        }`}
        title={currentEssay.published ? '取消发布' : '发布'}
      >
        {updatePublishedLoading === currentEssay.id ? (
          <Loader2 className="h-4 w-4 animate-spin" />
        ) : currentEssay.published ? (
          <Eye className="h-4 w-4" />
        ) : (
          <EyeOff className="h-4 w-4" />
        )}
      </button>
      <button
        onClick={() => onToggleRecommend(currentEssay)}
        disabled={updateRecommendLoading === currentEssay.id}
        className={`p-1.5 rounded-full transition-colors ${
          currentEssay.recommend
            ? 'bg-yellow-100/60 text-yellow-600 hover:bg-yellow-100/80'
            : 'bg-[rgb(var(--hover))]/60 text-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))]/80'
        }`}
        title={currentEssay.recommend ? '取消推荐' : '推荐'}
      >
        {updateRecommendLoading === currentEssay.id ? (
          <Loader2 className="h-4 w-4 animate-spin" />
        ) : currentEssay.recommend ? (
          <Star className="h-4 w-4 fill-yellow-500" />
        ) : (
          <StarOff className="h-4 w-4" />
        )}
      </button>
      <button
        onClick={() => onEdit(currentEssay)}
        className="p-1.5 rounded-full bg-blue-100/60 text-blue-600 hover:bg-blue-100/80 transition-colors"
        title="编辑"
      >
        <Edit3 className="h-4 w-4" />
      </button>
      <button
        onClick={() => onDelete(currentEssay.id as number)}
        className="p-1.5 rounded-full bg-red-100/60 text-red-600 hover:bg-red-100/80 transition-colors"
        title="删除"
      >
        <Trash2 className="h-4 w-4" />
      </button>
    </>
  )

  if (isMobile) {
    return (
      <div
        className={`bg-[rgb(var(--card))]/60 rounded-lg overflow-hidden border-[rgb(var(--border))]/30 ${
          skeleton ? '' : 'transition-colors'
        }`}
      >
        {/* 标题栏 */}
        <div className="bg-[rgb(var(--hover))]/60 px-4 py-3 border-b border-[rgb(var(--border))] flex justify-between items-center">
          <span className="text-sm text-[rgb(var(--muted))]">
            <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-16" />}>
              {() => <>序号: {index + 1}</>}
            </SkeletonSlot>
          </span>
          <div className="flex gap-2">
            <SkeletonSlot
              fallback={
                <>
                  <SkeletonBlock className="h-7 w-7 rounded-full" />
                  <SkeletonBlock className="h-7 w-7 rounded-full" />
                  <SkeletonBlock className="h-7 w-7 rounded-full" />
                  <SkeletonBlock className="h-7 w-7 rounded-full" />
                </>
              }
            >
              {() => (essay ? renderActions(essay) : null)}
            </SkeletonSlot>
          </div>
        </div>

        {/* 内容区域 */}
        <div className="p-4 space-y-3">
          <div>
            <span className="block text-xs text-[rgb(var(--muted))] mb-1">随笔标题</span>
            <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-3/4" />}>
              {() =>
                essay ? <span className="text-[rgb(var(--text))]">{essay.title}</span> : null
              }
            </SkeletonSlot>
          </div>

          <div>
            <span className="block text-xs text-[rgb(var(--muted))] mb-1">文件</span>
            <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-32" />}>
              {() => {
                if (!essay) return null
                const fileCounts = countFilesByType(essay.essayFileUrls || [])
                const totalFiles = fileCounts.images + fileCounts.videos + fileCounts.texts
                return totalFiles > 0 ? (
                  <div className="flex flex-wrap gap-2 text-sm text-[rgb(var(--text))]">
                    {renderFileStats(fileCounts)}
                  </div>
                ) : (
                  <span className="text-[rgb(var(--muted))] text-sm">无文件</span>
                )
              }}
            </SkeletonSlot>
          </div>

          <div>
            <span className="block text-xs text-[rgb(var(--muted))] mb-1">发布时间</span>
            <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-24" />}>
              {() =>
                essay ? (
                  <span className="text-[rgb(var(--muted))] text-sm">
                    {formatDate(essay.createTime)}
                  </span>
                ) : null
              }
            </SkeletonSlot>
          </div>
        </div>
      </div>
    )
  }

  // 桌面端表格行
  return (
    <tr className={skeleton ? '' : 'hover:bg-[rgb(var(--hover))]/60 transition-colors'}>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30 text-[rgb(var(--text))]">
        <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-6" />}>
          {() => index + 1}
        </SkeletonSlot>
      </td>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30 text-[rgb(var(--text))] max-w-xs truncate">
        <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-40 max-w-full" />}>
          {() => (essay ? essay.title : null)}
        </SkeletonSlot>
      </td>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30">
        <SkeletonSlot
          fallback={
            <div className="flex items-center gap-2">
              <SkeletonBlock className="h-4 w-12" />
              <SkeletonBlock className="h-4 w-16" />
            </div>
          }
        >
          {() => {
            if (!essay) return null
            const fileCounts = countFilesByType(essay.essayFileUrls || [])
            const totalFiles = fileCounts.images + fileCounts.videos + fileCounts.texts
            return totalFiles > 0 ? (
              <div className="flex items-center text-sm text-[rgb(var(--text))]">
                {renderFileStats(fileCounts)}
              </div>
            ) : (
              <span className="text-[rgb(var(--muted))] text-sm">无文件</span>
            )
          }}
        </SkeletonSlot>
      </td>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30 text-[rgb(var(--muted))] text-sm">
        <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-24" />}>
          {() => (essay ? formatDate(essay.createTime) : null)}
        </SkeletonSlot>
      </td>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30">
        <SkeletonSlot fallback={<SkeletonBlock className="h-7 w-7 rounded-full" />}>
          {() =>
            essay ? (
              <button
                onClick={() => onTogglePublished(essay)}
                disabled={updatePublishedLoading === essay.id}
                className={`p-1.5 rounded-full transition-colors ${
                  essay.published
                    ? 'bg-green-100/60 text-green-600 hover:bg-green-100/80'
                    : 'bg-[rgb(var(--hover))]/60 text-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))]/80'
                }`}
                title={essay.published ? '取消发布' : '发布'}
              >
                {updatePublishedLoading === essay.id ? (
                  <Loader2 className="h-4 w-4 animate-spin" />
                ) : essay.published ? (
                  <Eye className="h-4 w-4" />
                ) : (
                  <EyeOff className="h-4 w-4" />
                )}
              </button>
            ) : null
          }
        </SkeletonSlot>
      </td>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30">
        <SkeletonSlot fallback={<SkeletonBlock className="h-7 w-7 rounded-full" />}>
          {() =>
            essay ? (
              <button
                onClick={() => onToggleRecommend(essay)}
                disabled={updateRecommendLoading === essay.id}
                className={`p-1.5 rounded-full transition-colors ${
                  essay.recommend
                    ? 'bg-yellow-100/60 text-yellow-600 hover:bg-yellow-100/80'
                    : 'bg-[rgb(var(--hover))]/60 text-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))]/80'
                }`}
                title={essay.recommend ? '取消推荐' : '推荐'}
              >
                {updateRecommendLoading === essay.id ? (
                  <Loader2 className="h-4 w-4 animate-spin" />
                ) : essay.recommend ? (
                  <Star className="h-4 w-4 fill-yellow-500" />
                ) : (
                  <StarOff className="h-4 w-4" />
                )}
              </button>
            ) : null
          }
        </SkeletonSlot>
      </td>
      <td className="py-3 px-4 border-b border-[rgb(var(--border))]/30">
        <SkeletonSlot
          fallback={
            <div className="flex gap-2">
              <SkeletonBlock className="h-7 w-7 rounded-full" />
              <SkeletonBlock className="h-7 w-7 rounded-full" />
            </div>
          }
        >
          {() =>
            essay ? (
              <div className="flex gap-2">
                <button
                  onClick={() => onEdit(essay)}
                  className="p-1.5 rounded-full bg-blue-100/60 text-blue-600 hover:bg-blue-100/80 transition-colors"
                  title="编辑"
                >
                  <Edit3 className="h-4 w-4" />
                </button>
                <button
                  onClick={() => onDelete(essay.id as number)}
                  className="p-1.5 rounded-full bg-red-100/60 text-red-600 hover:bg-red-100/80 transition-colors"
                  title="删除"
                >
                  <Trash2 className="h-4 w-4" />
                </button>
              </div>
            ) : null
          }
        </SkeletonSlot>
      </td>
    </tr>
  )
}
