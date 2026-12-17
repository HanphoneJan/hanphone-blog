'use client'

import { MessageSquare, Plus, Trash2, Edit3 } from 'lucide-react'
import { Evaluation } from '../../types'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import {
  RefreshingContent,
  SkeletonScope,
  SkeletonSlot,
  resolveLoadingState,
} from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

interface EvaluationsTabProps {
  evaluations: Evaluation[]
  loading: boolean
  onAdd: () => void
  onEdit: (evaluation: Evaluation, index: number) => void
  onDelete: (index: number, id: number) => void
}

export function EvaluationsTab({ evaluations, loading, onAdd, onEdit, onDelete }: EvaluationsTabProps) {
  const forceSkeleton = useSkeletonPreview()
  const hasData = evaluations.length > 0
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData,
    forceSkeleton,
  })
  const evaluationRows: Array<{ key: string | number; evaluation?: Evaluation; index: number }> =
    showSkeleton
      ? Array.from({ length: 4 }, (_, index) => ({ key: `skeleton-${index}`, index }))
      : evaluations.map((evaluation, index) => ({ key: evaluation.id, evaluation, index }))
  return (
    <div className="bg-[rgb(var(--card))] backdrop-blur-sm rounded-b-xl shadow-sm border border-[rgb(var(--border))] border-t-0 overflow-hidden">
      <div className="py-3 px-6 border-b border-[rgb(var(--border))] flex justify-between items-center">
        <h2 className="text-lg font-semibold text-[rgb(var(--primary))] flex items-center">
          <MessageSquare className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />
          个人评价管理
        </h2>
        <button
          onClick={onAdd}
          className="px-3 py-1.5 rounded-lg bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary-hover))] text-white text-sm flex items-center transition-colors"
        >
          <Plus className="h-3.5 w-3.5 mr-1" />
          添加评价
        </button>
      </div>

      <div className="p-2 lg:p-4 min-h-[90vh]">
        {!showSkeleton && evaluations.length === 0 ? (
          <div className="text-center py-10 text-[rgb(var(--text-muted))]">暂无评价数据</div>
        ) : (
          <RefreshingContent refreshing={isRefreshing}>
            <SkeletonScope active={showSkeleton}>
              <div
                className="space-y-3"
                role={showSkeleton ? 'status' : undefined}
                aria-busy={showSkeleton || undefined}
                aria-label={showSkeleton ? '评价加载中' : undefined}
              >
                {evaluationRows.map(row => (
                  <div
                    key={row.key}
                    className="bg-[rgb(var(--card))] rounded-lg border border-[rgb(var(--border))] p-3 relative hover:bg-[rgb(var(--hover))] transition-all duration-300"
                  >
                    <SkeletonSlot
                      fallback={
                        <SkeletonBlock className="absolute top-3 right-3 h-4 w-4 rounded-sm" />
                      }
                    >
                      {() => (
                        <button
                          onClick={() => onDelete(row.index, row.evaluation!.id)}
                          className="absolute top-3 right-3 text-[rgb(var(--text-muted))] hover:text-red-500 transition-colors"
                        >
                          <Trash2 className="h-4 w-4" />
                        </button>
                      )}
                    </SkeletonSlot>
                    <SkeletonSlot
                      fallback={
                        <SkeletonBlock className="absolute top-3 right-10 h-4 w-4 rounded-sm" />
                      }
                    >
                      {() => (
                        <button
                          onClick={() => onEdit(row.evaluation!, row.index)}
                          className="absolute top-3 right-10 text-[rgb(var(--text-muted))] hover:text-[rgb(var(--primary))] transition-colors"
                        >
                          <Edit3 className="h-4 w-4" />
                        </button>
                      )}
                    </SkeletonSlot>
                    <SkeletonSlot
                      fallback={
                        <div className="pl-2 border-l-2 border-[rgb(var(--primary))] space-y-2">
                          <SkeletonBlock className="h-4 w-full" />
                          <SkeletonBlock className="h-4 w-2/3" />
                        </div>
                      }
                    >
                      {() => (
                        <p className="text-[rgb(var(--text))] leading-relaxed pl-2 border-l-2 border-[rgb(var(--primary))]">
                          {row.evaluation!.name}
                        </p>
                      )}
                    </SkeletonSlot>
                  </div>
                ))}
              </div>
            </SkeletonScope>
          </RefreshingContent>
        )}
      </div>
    </div>
  )
}
