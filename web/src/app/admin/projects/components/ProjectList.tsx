'use client'

import { Search, AlertCircle } from 'lucide-react'
import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import { useSkeletonPreview } from '@/lib/skeletonPreview'
import { Project, ProjectFilters } from '../types'
import { PROJECT_TYPES } from '../utils'
import ProjectCard from './ProjectCard'
import ProjectStats from './ProjectStats'
import { ProjectStats as ProjectStatsType } from '../types'

interface ProjectListProps {
  projects: Project[]
  filteredList: Project[]
  loading: boolean
  filters: ProjectFilters
  localInputValues: { [key: number]: { title?: string; content?: string; imageUrl?: string; url?: string; techInput?: string } }
  stats: ProjectStatsType
  updateRecommendLoading: number | null
  updatePublishedLoading: number | null
  onFilterChange: (name: keyof ProjectFilters, value: any) => void
  onResetFilters: () => void
  onEditTitle: (projectId: number | null) => void
  onSaveTitle: (projectId: number | null) => void
  onCancelEditTitle: (projectId: number | null) => void
  onEditContent: (projectId: number | null) => void
  onSaveContent: (projectId: number | null) => void
  onCancelEditContent: (projectId: number | null) => void
  onEditImage: (projectId: number | null) => void
  onSaveImage: (projectId: number | null) => void
  onCancelEditImage: (projectId: number | null) => void
  onEditUrl: (projectId: number | null) => void
  onSaveUrl: (projectId: number | null) => void
  onCancelEditUrl: (projectId: number | null) => void
  onLocalInputChange: (projectId: number, field: string, value: string) => void
  onTypeChange: (projectId: number | null, type: number) => void
  onShowTagInput: (projectId: number | null) => void
  onConfirmTagInput: (project: Project) => void
  onRemoveTag: (index: number, project: Project) => void
  onToggleRecommend: (project: Project) => void
  onTogglePublished: (project: Project) => void
  onDelete: (projectId: number | null) => void
}

/** 项目列表骨架：与 ProjectCard 的 12 栅格和字段区同构 */
function ProjectListSkeleton({ rows = 3 }: { rows?: number }) {
  return (
    <SkeletonGroup className="space-y-4" label="正在加载项目">
      {Array.from({ length: rows }).map((_, i) => (
        <div
          key={i}
          className="bg-[rgb(var(--card))] border border-[rgb(var(--border))] lg:rounded-lg p-4"
        >
          <div className="grid grid-cols-12 gap-4">
            {/* 图片区域 */}
            <div className="col-span-12 md:col-span-3 lg:col-span-3">
              <div className="flex flex-col items-center md:items-start">
                <SkeletonBlock className="mb-2 h-4 w-16 self-start" />
                <SkeletonBlock className="h-32 w-full rounded-lg md:h-36" />
              </div>
            </div>

            {/* 内容区域 */}
            <div className="col-span-12 md:col-span-9 lg:col-span-9">
              <div className="space-y-4">
                {/* 第一行：标题和类型 */}
                <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <div className="space-y-2">
                    <SkeletonBlock className="h-4 w-16" />
                    <SkeletonBlock className="h-6 w-3/4" />
                  </div>
                  <div className="space-y-2">
                    <SkeletonBlock className="h-4 w-16" />
                    <SkeletonBlock className="h-10 w-full rounded" />
                  </div>
                </div>

                {/* 第二行：描述和链接 */}
                <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <div className="space-y-2">
                    <SkeletonBlock className="h-4 w-16" />
                    <div className="space-y-1.5">
                      <SkeletonBlock className="h-4 w-full" />
                      <SkeletonBlock className="h-4 w-11/12" />
                      <SkeletonBlock className="h-4 w-2/3" />
                    </div>
                  </div>
                  <div className="space-y-2">
                    <SkeletonBlock className="h-4 w-16" />
                    <SkeletonBlock className="h-4 w-2/3" />
                  </div>
                </div>

                {/* 时间信息 */}
                <div className="flex flex-wrap gap-x-6 gap-y-1">
                  <SkeletonBlock className="h-3 w-28" />
                  <SkeletonBlock className="h-3 w-28" />
                </div>

                {/* 第三行：技术栈和操作按钮 */}
                <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                  <div className="flex items-center gap-2">
                    <SkeletonBlock className="h-4 w-12 shrink-0" />
                    <div className="flex flex-1 flex-wrap gap-1.5">
                      <SkeletonBlock className="h-6 w-14 rounded-full" />
                      <SkeletonBlock className="h-6 w-16 rounded-full" />
                      <SkeletonBlock className="h-6 w-16 rounded-full" />
                    </div>
                  </div>
                  <div className="flex items-end justify-end gap-2">
                    <SkeletonBlock className="h-9 w-24 rounded" />
                    <SkeletonBlock className="h-9 w-24 rounded" />
                    <SkeletonBlock className="h-9 w-20 rounded" />
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      ))}
    </SkeletonGroup>
  )
}

export const ProjectList = ({
  projects,
  filteredList,
  loading,
  filters,
  localInputValues,
  stats,
  updateRecommendLoading,
  updatePublishedLoading,
  onFilterChange,
  onResetFilters,
  onEditTitle,
  onSaveTitle,
  onCancelEditTitle,
  onEditContent,
  onSaveContent,
  onCancelEditContent,
  onEditImage,
  onSaveImage,
  onCancelEditImage,
  onEditUrl,
  onSaveUrl,
  onCancelEditUrl,
  onLocalInputChange,
  onTypeChange,
  onShowTagInput,
  onConfirmTagInput,
  onRemoveTag,
  onToggleRecommend,
  onTogglePublished,
  onDelete
}: ProjectListProps) => {
  const forceSkeleton = useSkeletonPreview()
  const showSkeleton = forceSkeleton || (loading && projects.length === 0)

  return (
    <div className="px-0 md:px-6 md:py-3 overflow-x-auto">
      {/* 统计面板 */}
      <ProjectStats stats={stats} />

      {/* 筛选区域 */}
      <div className="md:mb-4 p-3 bg-[rgb(var(--card))] lg:rounded-lg border border-[rgb(var(--border))]">
        <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
          <div className="space-y-1">
            <label className="block text-xs text-[rgb(var(--text-muted))]">项目类型</label>
            <select
              value={filters.type}
              onChange={e => onFilterChange('type', Number(e.target.value))}
              className="w-full px-3 py-1.5 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
            >
              <option value={-1}>全部类型</option>
              {PROJECT_TYPES.map(type => (
                <option key={type.id} value={type.id}>
                  {type.name}
                </option>
              ))}
            </select>
          </div>

          <div className="space-y-1">
            <label className="block text-xs text-[rgb(var(--text-muted))]">推荐状态</label>
            <select
              value={filters.status}
              onChange={e => onFilterChange('status', e.target.value)}
              className="w-full px-3 py-1.5 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
            >
              <option value="all">全部状态</option>
              <option value="recommended">已推荐</option>
              <option value="unrecommended">未推荐</option>
            </select>
          </div>

          <div className="space-y-1">
            <label className="block text-xs text-[rgb(var(--text-muted))]">发布状态</label>
            <select
              value={filters.publishStatus}
              onChange={e => onFilterChange('publishStatus', e.target.value)}
              className="w-full px-3 py-1.5 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
            >
              <option value="all">全部状态</option>
              <option value="published">已发布</option>
              <option value="unpublished">未发布</option>
            </select>
          </div>

          <div className="space-y-1">
            <label className="block text-xs text-[rgb(var(--text-muted))]">排序方式</label>
            <select
              value={filters.sortBy}
              onChange={e => onFilterChange('sortBy', e.target.value)}
              className="w-full px-3 py-1.5 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
            >
              <option value="created">创建时间</option>
              <option value="name">项目名称</option>
              <option value="progress">项目类型</option>
            </select>
          </div>

          <div className="space-y-1">
            <label className="block text-xs text-[rgb(var(--text-muted))]">标题搜索</label>
            <div className="relative">
              <input
                type="text"
                value={filters.searchQuery}
                onChange={e => onFilterChange('searchQuery', e.target.value)}
                placeholder="输入项目标题关键词搜索..."
                className="w-full pl-9 pr-3 py-1.5 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
              />
              <Search className="absolute left-3 top-1/2 transform -translate-y-1/2 h-4 w-4 text-[rgb(var(--text-muted))]" />
            </div>
          </div>
        </div>

        <div className="mt-3 flex justify-between items-center">
          <div className="text-xs text-[rgb(var(--text-muted))]">
            共 {filteredList.length} 个项目（筛选自 {projects.length} 个项目）
          </div>

          <button
            onClick={onResetFilters}
            className="px-3 py-1 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] transition-colors text-sm"
          >
            重置筛选
          </button>
        </div>
      </div>

      {showSkeleton ? (
        <ProjectListSkeleton />
      ) : filteredList.length > 0 ? (
        <div className="space-y-4">
          {filteredList.map((project) => {
            const projectId = project.id
            if (!projectId) return null

            return (
              <ProjectCard
                key={project.id}
                project={project}
                localValues={localInputValues[projectId] || {}}
                updateRecommendLoading={updateRecommendLoading === project.id}
                updatePublishedLoading={updatePublishedLoading === project.id}
                onEditTitle={onEditTitle}
                onSaveTitle={onSaveTitle}
                onCancelEditTitle={onCancelEditTitle}
                onEditContent={onEditContent}
                onSaveContent={onSaveContent}
                onCancelEditContent={onCancelEditContent}
                onEditImage={onEditImage}
                onSaveImage={onSaveImage}
                onCancelEditImage={onCancelEditImage}
                onEditUrl={onEditUrl}
                onSaveUrl={onSaveUrl}
                onCancelEditUrl={onCancelEditUrl}
                onLocalInputChange={onLocalInputChange}
                onTypeChange={onTypeChange}
                onShowTagInput={onShowTagInput}
                onConfirmTagInput={onConfirmTagInput}
                onRemoveTag={onRemoveTag}
                onToggleRecommend={onToggleRecommend}
                onTogglePublished={onTogglePublished}
                onDelete={onDelete}
              />
            )
          })}
        </div>
      ) : (
        <div className="text-center py-12 min-h-[90vh]">
          <AlertCircle className="mx-auto h-12 w-12 text-[rgb(var(--text-muted))] mb-4" />
          <p className="text-[rgb(var(--text-muted))]">暂无项目数据</p>
        </div>
      )}
    </div>
  )
}

export default ProjectList
