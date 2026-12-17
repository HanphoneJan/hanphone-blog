'use client'

import { Edit2, Save, X, Trash2, Loader2, Eye, EyeOff } from 'lucide-react'
import Image from 'next/image'
import Link from 'next/link'
import { Project } from '../types'
import { PROJECT_TYPES } from '../utils'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonSlot } from '@/components/shared/SkeletonMode'
import { ImageField } from '@/components/shared/ImageField'
import LinkManager from './LinkManager'
import StatusBadge from './StatusBadge'

interface ProjectCardProps {
  project?: Project
  skeleton?: boolean
  localValues: {
    title?: string
    content?: string
    imageUrl?: string
    url?: string
    techInput?: string
  }
  updateRecommendLoading: boolean
  updatePublishedLoading: boolean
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

export const ProjectCard = ({
  project,
  skeleton = false,
  localValues,
  updateRecommendLoading,
  updatePublishedLoading,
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
}: ProjectCardProps) => {
  return (
    <div
      className={`bg-[rgb(var(--card))] border border-[rgb(var(--border))] lg:rounded-lg p-4 ${
        skeleton ? '' : 'hover:bg-[rgb(var(--hover))] transition-all duration-150'
      }`}
    >
      <div className="grid grid-cols-12 gap-4">
        {/* 图片区域 */}
        <div className="col-span-12 md:col-span-3 lg:col-span-3">
          <div className="flex flex-col items-center md:items-start">
            <p className="text-xs sm:text-sm text-[rgb(var(--text-muted))] mb-2 self-start">
              项目图片
            </p>
            <SkeletonSlot fallback={<SkeletonBlock className="h-32 w-full rounded-lg md:h-36" />}>
              {() => {
                if (!project || !project.id) return null
                const projectId = project.id
                return project.editingImage ? (
                  <div className="w-full space-y-3">
                    <ImageField
                      value={localValues.imageUrl || project.pic_url}
                      onChange={url => onLocalInputChange(projectId, 'imageUrl', url)}
                      namespace="blog/project"
                      label="项目封面"
                      aspectRatio={16 / 9}
                      hint="上传本地图片或填入图片地址，二者选其一即可。"
                    />
                    <div className="flex gap-2">
                      <button
                        onClick={() => onSaveImage(project.id)}
                        className="px-3 py-2 rounded bg-green-500 text-white hover:bg-green-600 transition-colors text-sm"
                      >
                        保存
                      </button>
                      <button
                        onClick={() => onCancelEditImage(project.id)}
                        className="px-3 py-2 rounded bg-[rgb(var(--muted))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] transition-colors text-sm"
                      >
                        取消
                      </button>
                    </div>
                  </div>
                ) : (
                  <div className="relative group w-full">
                    <div className="relative w-full h-32 md:h-36 rounded-lg overflow-hidden border border-[rgb(var(--border))]">
                      <Image
                        src={project.pic_url}
                        alt={project.title}
                        fill
                        style={{ objectFit: 'cover' }}
                        sizes="(max-width: 768px) 100vw, (max-width: 1200px) 50vw, 33vw"
                      />
                    </div>
                    <button
                      onClick={() => onEditImage(project.id)}
                      className="absolute top-2 right-2 p-2 rounded-full bg-[rgb(var(--card))]/80 text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))] hover:text-[rgb(var(--text))] transition-colors opacity-0 group-hover:opacity-100 dark:bg-[rgb(var(--card))]/80 dark:text-[rgb(var(--text-muted))] dark:hover:bg-[rgb(var(--card))] dark:hover:text-[rgb(var(--text))]"
                      title="编辑图片"
                    >
                      <Edit2 className="h-4 w-4" />
                    </button>
                  </div>
                )
              }}
            </SkeletonSlot>
          </div>
        </div>

        {/* 内容区域 */}
        <div className="col-span-12 md:col-span-9 lg:col-span-9">
          <div className="space-y-4">
            {/* 第一行：标题和类型 */}
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {/* 项目标题 */}
              <div className="space-y-2">
                <p className="text-xs sm:text-sm text-[rgb(var(--text-muted))]">项目名称</p>
                <SkeletonSlot fallback={<SkeletonBlock className="h-6 w-3/4" />}>
                  {() => {
                    if (!project || !project.id) return null
                    const projectId = project.id
                    return project.editingTitle ? (
                      <div className="flex gap-2">
                        <input
                          value={localValues.title || ''}
                          onChange={e => onLocalInputChange(projectId, 'title', e.target.value)}
                          className="flex-1 px-3 py-2 rounded border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
                        />
                        <button
                          onClick={() => onSaveTitle(project.id)}
                          className="px-3 py-2 rounded bg-green-500 text-white hover:bg-green-600 transition-colors text-sm"
                        >
                          <Save className="h-4 w-4" />
                        </button>
                        <button
                          onClick={() => onCancelEditTitle(project.id)}
                          className="px-3 py-2 rounded bg-[rgb(var(--muted))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] transition-colors text-sm"
                        >
                          <X className="h-4 w-4" />
                        </button>
                      </div>
                    ) : (
                      <div className="flex items-center gap-2 group">
                        <h3 className="text-base sm:text-lg font-medium text-[rgb(var(--text))] truncate">
                          {project.title}
                        </h3>
                        <button
                          onClick={() => onEditTitle(project.id)}
                          className="p-1 rounded text-[rgb(var(--text-muted))] hover:text-[rgb(var(--text))] transition-colors opacity-0 group-hover:opacity-100"
                          title="编辑标题"
                        >
                          <Edit2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    )
                  }}
                </SkeletonSlot>
              </div>

              {/* 项目类型 */}
              <div className="space-y-2">
                <p className="text-xs sm:text-sm text-[rgb(var(--text-muted))]">项目类型</p>
                <SkeletonSlot fallback={<SkeletonBlock className="h-10 w-full rounded" />}>
                  {() =>
                    project && project.id ? (
                      <select
                        value={project.type}
                        onChange={e => onTypeChange(project.id, Number(e.target.value))}
                        className="w-full px-3 py-2 rounded border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
                      >
                        {PROJECT_TYPES.map(type => (
                          <option key={type.id} value={type.id}>
                            {type.name}
                          </option>
                        ))}
                      </select>
                    ) : null
                  }
                </SkeletonSlot>
              </div>
            </div>

            {/* 第二行：描述和链接 */}
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {/* 项目描述 */}
              <div className="space-y-2">
                <p className="text-xs sm:text-sm text-[rgb(var(--text-muted))]">项目描述</p>
                <SkeletonSlot
                  fallback={
                    <div className="space-y-1.5">
                      <SkeletonBlock className="h-4 w-full" />
                      <SkeletonBlock className="h-4 w-11/12" />
                      <SkeletonBlock className="h-4 w-2/3" />
                    </div>
                  }
                >
                  {() => {
                    if (!project || !project.id) return null
                    const projectId = project.id
                    return project.editingContent ? (
                      <div className="space-y-2">
                        <textarea
                          value={localValues.content || ''}
                          onChange={e => onLocalInputChange(projectId, 'content', e.target.value)}
                          rows={3}
                          className="w-full px-3 py-2 rounded border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
                        />
                        <div className="flex gap-2">
                          <button
                            onClick={() => onSaveContent(project.id)}
                            className="px-3 py-2 rounded bg-green-500 text-white hover:bg-green-600 transition-colors text-sm"
                          >
                            保存
                          </button>
                          <button
                            onClick={() => onCancelEditContent(project.id)}
                            className="px-3 py-2 rounded bg-[rgb(var(--muted))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] transition-colors text-sm"
                          >
                            取消
                          </button>
                        </div>
                      </div>
                    ) : (
                      <div className="group">
                        <p className="text-sm text-[rgb(var(--text))] line-clamp-3">
                          {project.content}
                        </p>
                        <button
                          onClick={() => onEditContent(project.id)}
                          className="mt-1 p-1 rounded text-[rgb(var(--text-muted))] hover:text-[rgb(var(--text))] transition-colors opacity-0 group-hover:opacity-100"
                          title="编辑描述"
                        >
                          <Edit2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    )
                  }}
                </SkeletonSlot>
              </div>

              {/* 项目链接 */}
              <div className="space-y-2">
                <p className="text-xs sm:text-sm text-[rgb(var(--text-muted))]">项目地址</p>
                <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-2/3" />}>
                  {() => {
                    if (!project || !project.id) return null
                    const projectId = project.id
                    return project.editingUrl ? (
                      <div className="space-y-2">
                        <input
                          value={localValues.url || ''}
                          onChange={e => onLocalInputChange(projectId, 'url', e.target.value)}
                          className="w-full px-3 py-2 rounded border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] text-sm focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
                        />
                        <div className="flex gap-2">
                          <button
                            onClick={() => onSaveUrl(project.id)}
                            className="px-3 py-2 rounded bg-green-500 text-white hover:bg-green-600 transition-colors text-sm"
                          >
                            保存
                          </button>
                          <button
                            onClick={() => onCancelEditUrl(project.id)}
                            className="px-3 py-2 rounded bg-[rgb(var(--muted))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] transition-colors text-sm"
                          >
                            取消
                          </button>
                        </div>
                      </div>
                    ) : (
                      <div className="flex items-center gap-2 group">
                        <Link
                          href={project.url}
                          target="_blank"
                          rel="noopener"
                          className="text-sm text-[rgb(var(--primary))] hover:text-[rgb(var(--primary-hover))] truncate"
                        >
                          {project.url}
                        </Link>
                        <button
                          onClick={() => onEditUrl(project.id)}
                          className="p-1 rounded text-[rgb(var(--text-muted))] hover:text-[rgb(var(--text))] transition-colors opacity-0 group-hover:opacity-100"
                          title="编辑链接"
                        >
                          <Edit2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    )
                  }}
                </SkeletonSlot>
              </div>
            </div>

            {/* 时间信息（只读，自动维护） */}
            <div className="flex flex-wrap gap-x-6 gap-y-1 text-xs text-[rgb(var(--text-muted))]">
              <span className="inline-flex items-center gap-1">
                创建时间：
                <SkeletonSlot fallback={<SkeletonBlock className="h-3 w-24" />}>
                  {() =>
                    project?.createdTime
                      ? new Date(project.createdTime).toLocaleDateString('zh-CN')
                      : '-'
                  }
                </SkeletonSlot>
              </span>
              <span className="inline-flex items-center gap-1">
                更新时间：
                <SkeletonSlot fallback={<SkeletonBlock className="h-3 w-24" />}>
                  {() =>
                    project?.updateTime
                      ? new Date(project.updateTime).toLocaleDateString('zh-CN')
                      : '-'
                  }
                </SkeletonSlot>
              </span>
            </div>

            {/* 第三行：技术栈和操作按钮 */}
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {/* 技术栈 */}
              <SkeletonSlot
                fallback={
                  <div className="flex items-center gap-2">
                    <SkeletonBlock className="h-4 w-12 shrink-0" />
                    <div className="flex flex-1 flex-wrap gap-1.5">
                      <SkeletonBlock className="h-6 w-14 rounded-full" />
                      <SkeletonBlock className="h-6 w-16 rounded-full" />
                      <SkeletonBlock className="h-6 w-16 rounded-full" />
                    </div>
                  </div>
                }
              >
                {() =>
                  project && project.id ? (
                    <LinkManager
                      project={project}
                      localInputValues={{ [project.id]: localValues }}
                      onShowInput={onShowTagInput}
                      onConfirmInput={onConfirmTagInput}
                      onRemoveTag={onRemoveTag}
                      onInputChange={onLocalInputChange}
                    />
                  ) : null
                }
              </SkeletonSlot>

              {/* 操作按钮 */}
              <div className="flex items-end justify-end gap-2">
                <SkeletonSlot
                  fallback={
                    <>
                      <SkeletonBlock className="h-9 w-24 rounded" />
                      <SkeletonBlock className="h-9 w-24 rounded" />
                      <SkeletonBlock className="h-9 w-20 rounded" />
                    </>
                  }
                >
                  {() =>
                    project && project.id ? (
                      <>
                        <button
                          onClick={() => onTogglePublished(project)}
                          disabled={updatePublishedLoading}
                          className={`px-4 py-2 rounded transition-colors text-sm flex items-center gap-2 ${
                            project.published
                              ? 'bg-green-100/60 text-green-600 hover:bg-green-100/80'
                              : 'bg-[rgb(var(--hover))] text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--muted))]'
                          }`}
                          title={project.published ? '取消发布' : '发布'}
                        >
                          {updatePublishedLoading ? (
                            <Loader2 className="h-4 w-4 animate-spin" />
                          ) : project.published ? (
                            <Eye className="h-4 w-4" />
                          ) : (
                            <EyeOff className="h-4 w-4" />
                          )}
                          {project.published ? '已发布' : '未发布'}
                        </button>

                        <StatusBadge
                          recommend={project.recommend}
                          loading={updateRecommendLoading}
                          onClick={() => onToggleRecommend(project)}
                        />

                        <button
                          onClick={() => onDelete(project.id)}
                          className="px-4 py-2 rounded bg-red-100/60 text-red-600 hover:bg-red-100/80 transition-colors text-sm flex items-center gap-2"
                        >
                          <Trash2 className="h-4 w-4" />
                          删除
                        </button>
                      </>
                    ) : null
                  }
                </SkeletonSlot>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  )
}

export default ProjectCard
