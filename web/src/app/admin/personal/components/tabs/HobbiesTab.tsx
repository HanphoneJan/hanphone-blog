'use client'

import Image from 'next/image'
import { Heart, Plus, Trash2, Edit3 } from 'lucide-react'
import { Hobby } from '../../types'
import { getIcon } from '../../utils'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import {
  RefreshingContent,
  SkeletonScope,
  SkeletonSlot,
  resolveLoadingState,
} from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

interface HobbiesTabProps {
  hobbies: Hobby[]
  loading: boolean
  onAdd: () => void
  onEdit: (hobby: Hobby, index: number) => void
  onDelete: (index: number, id: number) => void
}

export function HobbiesTab({ hobbies, loading, onAdd, onEdit, onDelete }: HobbiesTabProps) {
  const forceSkeleton = useSkeletonPreview()
  const hasData = hobbies.length > 0
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData,
    forceSkeleton,
  })
  const hobbyRows: Array<{ key: string | number; hobby?: Hobby; index: number }> = showSkeleton
    ? Array.from({ length: 10 }, (_, index) => ({ key: `skeleton-${index}`, index }))
    : hobbies.map((hobby, index) => ({ key: hobby.id, hobby, index }))
  return (
    <div className="bg-[rgb(var(--card))] backdrop-blur-sm rounded-b-xl shadow-sm border border-[rgb(var(--border))] border-t-0 overflow-hidden">
      <div className="py-3 px-6 border-b border-[rgb(var(--border))] flex justify-between items-center">
        <h2 className="text-lg font-semibold text-[rgb(var(--primary))] flex items-center">
          <Heart className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />
          爱好管理
        </h2>
        <button
          onClick={onAdd}
          className="px-3 py-1.5 rounded-lg bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary-hover))] text-white text-sm flex items-center transition-colors"
        >
          <Plus className="h-3.5 w-3.5 mr-1" />
          添加爱好
        </button>
      </div>

      <div className="p-2 lg:p-4 min-h-[90vh]">
        {!showSkeleton && hobbies.length === 0 ? (
          <div className="text-center py-10 text-[rgb(var(--text-muted))]">暂无爱好数据</div>
        ) : (
          <RefreshingContent refreshing={isRefreshing}>
            <SkeletonScope active={showSkeleton}>
              <div
                className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-4"
                role={showSkeleton ? 'status' : undefined}
                aria-busy={showSkeleton || undefined}
                aria-label={showSkeleton ? '爱好加载中' : undefined}
              >
                {hobbyRows.map(row => (
                  <div
                    key={row.key}
                    className="bg-[rgb(var(--card))] rounded-xl border border-[rgb(var(--border))] overflow-hidden transition-all duration-300 hover:bg-[rgb(var(--hover))] hover:shadow-lg relative w-full max-w-[240px] mx-auto"
                  >
                    <SkeletonSlot
                      fallback={
                        <SkeletonBlock className="absolute top-2 right-2 h-5 w-5 rounded-full z-10" />
                      }
                    >
                      {() => (
                        <button
                          onClick={e => {
                            e.stopPropagation()
                            onDelete(row.index, row.hobby!.id)
                          }}
                          className="absolute top-2 right-2 bg-[rgb(var(--overlay))]/50 rounded-full p-1 text-slate-300 hover:text-red-500 transition-colors z-10"
                          aria-label="删除爱好"
                        >
                          <Trash2 className="h-3 w-3 sm:h-4 sm:w-4" />
                        </button>
                      )}
                    </SkeletonSlot>
                    <SkeletonSlot
                      fallback={
                        <SkeletonBlock className="absolute top-2 left-2 h-5 w-5 rounded-full z-10" />
                      }
                    >
                      {() => (
                        <button
                          onClick={e => {
                            e.stopPropagation()
                            onEdit(row.hobby!, row.index)
                          }}
                          className="absolute top-2 left-2 bg-[rgb(var(--overlay))]/50 rounded-full p-1 text-slate-300 hover:text-[rgb(var(--primary))] transition-colors z-10"
                          aria-label="编辑爱好"
                        >
                          <Edit3 className="h-3 w-3 sm:h-4 sm:w-4" />
                        </button>
                      )}
                    </SkeletonSlot>

                    <SkeletonSlot
                      fallback={<SkeletonBlock className="h-32 w-full rounded-none" />}
                    >
                      {() => (
                        <a
                          href={row.hobby!.url}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="block h-32 overflow-hidden relative"
                        >
                          <Image
                            src={row.hobby!.pic_url}
                            alt={row.hobby!.name}
                            fill
                            className="object-cover w-full h-full transition-transform duration-700 hover:scale-110"
                          />
                        </a>
                      )}
                    </SkeletonSlot>

                    <div className="p-3">
                      <div className="flex items-center mb-2">
                        <SkeletonSlot
                          fallback={<SkeletonBlock className="mr-2 h-4 w-4 rounded-sm" />}
                        >
                          {() => (
                            <span className="mr-2 text-[rgb(var(--primary))]">
                              {getIcon(row.hobby!.icon_src)}
                            </span>
                          )}
                        </SkeletonSlot>
                        <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-24" />}>
                          {() => (
                            <h3 className="text-sm sm:text-base font-semibold text-[rgb(var(--text))]">
                              {row.hobby!.name}
                            </h3>
                          )}
                        </SkeletonSlot>
                      </div>
                      <SkeletonSlot
                        fallback={
                          <div className="space-y-1.5">
                            <SkeletonBlock className="h-3 w-full" />
                            <SkeletonBlock className="h-3 w-4/5" />
                          </div>
                        }
                      >
                        {() => (
                          <p className="text-[rgb(var(--text-muted))] text-xs sm:text-sm line-clamp-2">
                            {row.hobby!.desc}
                          </p>
                        )}
                      </SkeletonSlot>
                    </div>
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
