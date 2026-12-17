'use client'

import Image from 'next/image'
import { Star, Trash2, ExternalLink, Loader2, Check, X, Eye, EyeOff, FileText, Wand2, Rss } from 'lucide-react'
import { ASSETS } from '@/lib/constants'
import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import {
  SkeletonScope,
  SkeletonSlot,
  RefreshingContent,
  resolveLoadingState
} from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'
import { ImageField } from '@/components/shared'
import { LINK_TYPES } from '../types'
import type { FriendLink, LocalInputValues } from '../types'

interface LinkTableProps {
  filteredList: FriendLink[]
  loading: boolean
  localInputValues: LocalInputValues
  updateRecommendLoading: number | null
  updatePublishedLoading: number | null
  parsingLoading: number | null
  onEditName: (id: number | null) => void
  onSaveName: (id: number | null) => void
  onCancelEditName: (id: number | null) => void
  onEditDescription: (id: number | null) => void
  onSaveDescription: (id: number | null) => void
  onCancelEditDescription: (id: number | null) => void
  onEditAvatar: (id: number | null) => void
  onSaveAvatar: (id: number | null) => void
  onCancelEditAvatar: (id: number | null) => void
  onEditSiteshot: (id: number | null) => void
  onSaveSiteshot: (id: number | null) => void
  onCancelEditSiteshot: (id: number | null) => void
  onEditRss: (id: number | null) => void
  onSaveRss: (id: number | null) => void
  onCancelEditRss: (id: number | null) => void
  onEditNickname: (id: number | null) => void
  onSaveNickname: (id: number | null) => void
  onCancelEditNickname: (id: number | null) => void
  onEditUrl: (id: number | null) => void
  onSaveUrl: (id: number | null) => void
  onCancelEditUrl: (id: number | null) => void
  onEditColor: (id: number | null) => void
  onSaveColor: (id: number | null) => void
  onCancelEditColor: (id: number | null) => void
  onEditLinkUrl: (id: number | null) => void
  onSaveLinkUrl: (id: number | null) => void
  onCancelEditLinkUrl: (id: number | null) => void
  onTypeChange: (id: number | null, type: string) => void
  onLocalInputChange: (id: number, field: string, value: string) => void
  onToggleRecommend: (link: FriendLink) => void
  onTogglePublished: (link: FriendLink) => void
  onParseApplyText: (link: FriendLink) => void
  onDelete: (id: number | null) => void
}

type LinkRowProps = Omit<LinkTableProps, 'filteredList' | 'loading'> & {
  link?: FriendLink
  skeleton?: boolean
}

function renderImagePreview(url: string, alt: string, size: 'sm' | 'md' = 'sm') {
  const dimensions = size === 'sm' ? 'w-8 h-8' : 'w-12 h-8'
  if (!url) {
    return (
      <div className={`${dimensions} bg-[rgb(var(--muted))] rounded flex items-center justify-center text-xs text-[rgb(var(--muted))]`}>
        无
      </div>
    )
  }
  return (
    <div className={`${dimensions} relative rounded overflow-hidden border border-[rgb(var(--border))]`}>
      <Image
        src={url}
        alt={alt}
        fill
        className="object-cover"
        onError={(e) => {
          (e.target as HTMLImageElement).src = ASSETS.DEFAULT_AVATAR
        }}
      />
    </div>
  )
}

/** 友链行：真实内容与骨架共用同一套三行布局，叶子内容由 SkeletonSlot 切换 */
function LinkRow({
  link,
  skeleton = false,
  localInputValues,
  updateRecommendLoading,
  updatePublishedLoading,
  parsingLoading,
  onEditName,
  onSaveName,
  onCancelEditName,
  onEditDescription,
  onSaveDescription,
  onCancelEditDescription,
  onEditAvatar,
  onSaveAvatar,
  onCancelEditAvatar,
  onEditSiteshot,
  onSaveSiteshot,
  onCancelEditSiteshot,
  onEditRss,
  onSaveRss,
  onCancelEditRss,
  onEditNickname,
  onSaveNickname,
  onCancelEditNickname,
  onEditUrl,
  onSaveUrl,
  onCancelEditUrl,
  onEditColor,
  onSaveColor,
  onCancelEditColor,
  onEditLinkUrl,
  onSaveLinkUrl,
  onCancelEditLinkUrl,
  onTypeChange,
  onLocalInputChange,
  onToggleRecommend,
  onTogglePublished,
  onParseApplyText,
  onDelete
}: LinkRowProps) {
  // 获取本地输入值
  const getLocalValue = (id: number, field: string) => {
    return localInputValues[id]?.[field as keyof typeof localInputValues[number]] || ''
  }

  // 渲染可编辑字段
  const renderEditableField = (
    currentLink: FriendLink,
    field: string,
    editing: boolean,
    onEdit: () => void,
    onSave: () => void,
    onCancel: () => void,
    value: string,
    placeholder: string,
    isTextarea = false
  ) => {
    if (editing) {
      return (
        <div className="flex items-center gap-1">
          {isTextarea ? (
            <textarea
              value={getLocalValue(currentLink.id!, field)}
              onChange={e => onLocalInputChange(currentLink.id!, field, e.target.value)}
              placeholder={placeholder}
              rows={2}
              className="flex-1 min-w-0 px-2 py-1 text-xs rounded border-[rgb(var(--border))] bg-[rgb(var(--bg))] focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))] resize-none"
            />
          ) : (
            <input
              type="text"
              value={getLocalValue(currentLink.id!, field)}
              onChange={e => onLocalInputChange(currentLink.id!, field, e.target.value)}
              placeholder={placeholder}
              className="flex-1 min-w-0 px-2 py-1 text-xs rounded border-[rgb(var(--border))] bg-[rgb(var(--bg))] focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
            />
          )}
          <button
            onClick={onSave}
            className="p-1 text-green-500 hover:bg-green-50 rounded"
          >
            <Check className="w-3 h-3" />
          </button>
          <button
            onClick={onCancel}
            className="p-1 text-red-500 hover:bg-red-50 rounded"
          >
            <X className="w-3 h-3" />
          </button>
        </div>
      )
    }

    return (
      <div
        onClick={onEdit}
        className="cursor-pointer hover:bg-[rgb(var(--hover))] px-2 py-1 rounded transition-colors truncate"
        title={value || placeholder}
      >
        {value || <span className="text-[rgb(var(--muted))] italic">{placeholder}</span>}
      </div>
    )
  }

  return (
    <div
      className={`p-3 rounded-lg border ${skeleton ? '' : 'transition-all'} ${
        skeleton
          ? 'bg-[rgb(var(--card))] border-[rgb(var(--border))]'
          : link?.published
          ? 'bg-[rgb(var(--card))] border-[rgb(var(--border))]'
          : 'bg-yellow-50 dark:bg-yellow-900/10 border-yellow-200 dark:border-yellow-800'
      }`}
    >
      {/* 第一行：头像、名称、类型、状态、操作 */}
      <div className="flex items-center gap-3 mb-2">
        {/* 头像（可编辑） */}
        <div className={skeleton ? 'flex-shrink-0' : link?.editingAvatar ? 'flex-1 min-w-0' : 'flex-shrink-0'}>
          <SkeletonSlot fallback={<SkeletonBlock className="h-8 w-8 rounded shrink-0" />}>
            {() => {
              if (!link) return null
              return link.editingAvatar ? (
                <div className="flex items-start gap-1">
                  <ImageField
                    value={getLocalValue(link.id!, 'avatar')}
                    onChange={url => onLocalInputChange(link.id!, 'avatar', url)}
                    label="头像"
                    namespace="blog/friendlink"
                    round
                    previewSize={72}
                    uploadText="上传头像"
                    className="flex-1 min-w-0"
                  />
                  <div className="flex items-center gap-1 pt-6 shrink-0">
                    <button onClick={() => onSaveAvatar(link.id)} className="p-1 text-green-500 hover:bg-green-50 rounded">
                      <Check className="w-3 h-3" />
                    </button>
                    <button onClick={() => onCancelEditAvatar(link.id)} className="p-1 text-red-500 hover:bg-red-50 rounded">
                      <X className="w-3 h-3" />
                    </button>
                  </div>
                </div>
              ) : (
                <div onClick={() => onEditAvatar(link.id)} className="cursor-pointer" title="点击编辑头像">
                  {renderImagePreview(link.avatar, link.name || '头像', 'sm')}
                </div>
              )
            }}
          </SkeletonSlot>
        </div>

        {/* 名称 */}
        <div className="flex-1 min-w-0">
          <SkeletonSlot
            fallback={
              <div className="px-2 py-1">
                <SkeletonBlock className="h-4 w-40 max-w-full" />
              </div>
            }
          >
            {() => {
              if (!link) return null
              return link.name ? (
                renderEditableField(
                  link,
                  'name',
                  link.editingName || false,
                  () => onEditName(link.id),
                  () => onSaveName(link.id),
                  () => onCancelEditName(link.id),
                  link.name,
                  '网站名称'
                )
              ) : link.applyText ? (
                <div className="flex items-center gap-2">
                  <span className="text-yellow-600 dark:text-yellow-400 text-xs font-medium">
                    {link.applyText.slice(0, 20)}{link.applyText.length > 20 ? '...' : ''}
                  </span>
                  <span className="text-[rgb(var(--muted))] text-[10px]">(待解析)</span>
                </div>
              ) : (
                <span className="text-[rgb(var(--muted))] text-xs italic">未命名</span>
              )
            }}
          </SkeletonSlot>
        </div>

        {/* 类型选择 */}
        <SkeletonSlot fallback={<SkeletonBlock className="h-7 w-14 rounded shrink-0" />}>
          {() =>
            link ? (
              <select
                value={link.type}
                onChange={e => onTypeChange(link.id, e.target.value)}
                className="px-2 py-1 text-xs rounded border-[rgb(var(--border))] bg-[rgb(var(--bg))]"
              >
                {LINK_TYPES.map(type => (
                  <option key={type.id} value={type.id}>{type.name}</option>
                ))}
              </select>
            ) : null
          }
        </SkeletonSlot>

        {/* 状态标签 */}
        <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-14 rounded-full shrink-0" />}>
          {() =>
            link ? (
              <span className={`px-2 py-0.5 text-xs rounded-full ${
                link.published
                  ? 'bg-green-100 text-green-700 dark:bg-green-900/30 dark:text-green-400'
                  : 'bg-yellow-100 text-yellow-700 dark:bg-yellow-900/30 dark:text-yellow-400'
              }`}>
                {link.published ? '已发布' : '待审核'}
              </span>
            ) : null
          }
        </SkeletonSlot>

        {/* 操作按钮 */}
        <div className="flex items-center gap-1">
          <SkeletonSlot
            fallback={
              <>
                <SkeletonBlock className="h-7 w-7 rounded shrink-0" />
                <SkeletonBlock className="h-7 w-7 rounded shrink-0" />
                <SkeletonBlock className="h-7 w-7 rounded shrink-0" />
                <SkeletonBlock className="h-7 w-7 rounded shrink-0" />
              </>
            }
          >
            {() => {
              if (!link) return null
              return (
                <>
                  {/* 审核开关 */}
                  <button
                    onClick={() => onTogglePublished(link)}
                    disabled={updatePublishedLoading === link.id}
                    className={`p-1.5 rounded transition-colors ${
                      link.published
                        ? 'text-green-500 hover:bg-green-50'
                        : 'text-yellow-500 hover:bg-yellow-50'
                    }`}
                    title={link.published ? '取消发布' : '审核发布'}
                  >
                    {updatePublishedLoading === link.id ? (
                      <Loader2 className="w-4 h-4 animate-spin" />
                    ) : link.published ? (
                      <Eye className="w-4 h-4" />
                    ) : (
                      <EyeOff className="w-4 h-4" />
                    )}
                  </button>

                  {/* 推荐 */}
                  <button
                    onClick={() => onToggleRecommend(link)}
                    disabled={updateRecommendLoading === link.id}
                    className={`p-1.5 rounded transition-colors ${
                      link.recommend
                        ? 'text-yellow-500 hover:bg-yellow-50'
                        : 'text-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))]'
                    }`}
                    title={link.recommend ? '取消推荐' : '设为推荐'}
                  >
                    {updateRecommendLoading === link.id ? (
                      <Loader2 className="w-4 h-4 animate-spin" />
                    ) : (
                      <Star className={`w-4 h-4 ${link.recommend ? 'fill-current' : ''}`} />
                    )}
                  </button>

                  {/* 解析按钮（有applyText时显示） */}
                  {link.applyText && (
                    <button
                      onClick={() => onParseApplyText(link)}
                      disabled={parsingLoading === link.id}
                      className="p-1.5 rounded text-purple-500 hover:bg-purple-50 transition-colors"
                      title="解析申请文本"
                    >
                      {parsingLoading === link.id ? (
                        <Loader2 className="w-4 h-4 animate-spin" />
                      ) : (
                        <Wand2 className="w-4 h-4" />
                      )}
                    </button>
                  )}

                  {/* 访问 */}
                  {link.url ? (
                    <a
                      href={link.url}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="p-1.5 rounded text-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))]"
                      title="访问网站"
                    >
                      <ExternalLink className="w-4 h-4" />
                    </a>
                  ) : (
                    <span className="p-1.5 rounded text-[rgb(var(--muted))]/30 cursor-not-allowed" title="暂无网址">
                      <ExternalLink className="w-4 h-4" />
                    </span>
                  )}

                  {/* 删除 */}
                  <button
                    onClick={() => onDelete(link.id)}
                    className="p-1.5 rounded text-red-500 hover:bg-red-50"
                    title="删除"
                  >
                    <Trash2 className="w-4 h-4" />
                  </button>
                </>
              )
            }}
          </SkeletonSlot>
        </div>
      </div>

      {/* 第二行：URL + 回访地址 + 描述 同一行 */}
      <div className="flex flex-wrap items-center gap-x-4 gap-y-1 mb-1 text-xs">
        <div className="flex items-center min-w-0 flex-1" style={{ minWidth: '100px' }}>
          <span className="text-[rgb(var(--muted))] shrink-0">URL: </span>
          <SkeletonSlot
            fallback={
              <div className="px-2 py-1 min-w-0 flex-1">
                <SkeletonBlock className="h-3 w-full max-w-[180px]" />
              </div>
            }
          >
            {() => {
              if (!link) return null
              return link.url ? (
                renderEditableField(
                  link,
                  'url',
                  link.editingUrl || false,
                  () => onEditUrl(link.id),
                  () => onSaveUrl(link.id),
                  () => onCancelEditUrl(link.id),
                  link.url,
                  '网站地址'
                )
              ) : (
                <span className="text-yellow-600 dark:text-yellow-400 text-xs">待补充</span>
              )
            }}
          </SkeletonSlot>
        </div>
        <div className="flex items-center min-w-0 flex-1" style={{ minWidth: '100px' }}>
          <span className="text-[rgb(var(--muted))] shrink-0">回访: </span>
          <SkeletonSlot
            fallback={
              <div className="px-2 py-1 min-w-0 flex-1">
                <SkeletonBlock className="h-3 w-full max-w-[180px]" />
              </div>
            }
          >
            {() => {
              if (!link) return null
              return renderEditableField(
                link,
                'link_url',
                link.editingLinkUrl || false,
                () => onEditLinkUrl(link.id),
                () => onSaveLinkUrl(link.id),
                () => onCancelEditLinkUrl(link.id),
                link.link_url || '',
                '回访地址'
              )
            }}
          </SkeletonSlot>
        </div>
        <div className="flex items-center min-w-0 flex-1" style={{ minWidth: '100px' }}>
          <span className="text-[rgb(var(--muted))] shrink-0">描述: </span>
          <SkeletonSlot
            fallback={
              <div className="px-2 py-1 min-w-0 flex-1">
                <SkeletonBlock className="h-3 w-full max-w-[180px]" />
              </div>
            }
          >
            {() => {
              if (!link) return null
              return renderEditableField(
                link,
                'description',
                link.editingDescription || false,
                () => onEditDescription(link.id),
                () => onSaveDescription(link.id),
                () => onCancelEditDescription(link.id),
                link.description,
                '网站描述'
              )
            }}
          </SkeletonSlot>
        </div>
      </div>

      {/* 第三行：昵称、RSS、截图、颜色、创建时间 */}
      <div className="flex flex-wrap items-center gap-3 text-xs">
        {/* 昵称 */}
        <div className="flex items-center gap-1">
          <span className="text-[rgb(var(--muted))]">昵称:</span>
          <SkeletonSlot
            fallback={
              <div className="px-2 py-1">
                <SkeletonBlock className="h-3 w-16" />
              </div>
            }
          >
            {() => {
              if (!link) return null
              return renderEditableField(
                link,
                'nickname',
                link.editingNickname || false,
                () => onEditNickname(link.id),
                () => onSaveNickname(link.id),
                () => onCancelEditNickname(link.id),
                link.nickname || '',
                '-'
              )
            }}
          </SkeletonSlot>
        </div>

        {/* RSS（可编辑） */}
        <div className="flex items-center gap-1">
          <Rss className="w-3 h-3 text-[rgb(var(--muted))]" />
          <SkeletonSlot
            fallback={
              <div className="px-2 py-1">
                <SkeletonBlock className="h-3 w-20" />
              </div>
            }
          >
            {() => {
              if (!link) return null
              return renderEditableField(
                link,
                'rss',
                link.editingRss || false,
                () => onEditRss(link.id),
                () => onSaveRss(link.id),
                () => onCancelEditRss(link.id),
                link.rss || '',
                '-'
              )
            }}
          </SkeletonSlot>
        </div>

        {/* 站点截图（可编辑） */}
        <div className={skeleton ? 'flex items-center gap-1' : link?.editingSiteshot ? 'flex flex-wrap items-start gap-1 w-full' : 'flex items-center gap-1'}>
          <span className="text-[rgb(var(--muted))] shrink-0">截图:</span>
          <SkeletonSlot fallback={<SkeletonBlock className="h-8 w-12 rounded" />}>
            {() => {
              if (!link) return null
              return link.editingSiteshot ? (
                <div className="flex items-start gap-1 flex-1 min-w-0">
                  <ImageField
                    value={getLocalValue(link.id!, 'siteshot')}
                    onChange={url => onLocalInputChange(link.id!, 'siteshot', url)}
                    label="站点截图"
                    namespace="blog/friendlink"
                    aspectRatio={16 / 9}
                    previewSize={160}
                    className="flex-1 min-w-0"
                  />
                  <div className="flex items-center gap-1 pt-6 shrink-0">
                    <button onClick={() => onSaveSiteshot(link.id)} className="p-1 text-green-500 hover:bg-green-50 rounded">
                      <Check className="w-3 h-3" />
                    </button>
                    <button onClick={() => onCancelEditSiteshot(link.id)} className="p-1 text-red-500 hover:bg-red-50 rounded">
                      <X className="w-3 h-3" />
                    </button>
                  </div>
                </div>
              ) : (
                <div onClick={() => onEditSiteshot(link.id)} className="cursor-pointer" title="点击编辑截图">
                  {link.siteshot ? renderImagePreview(link.siteshot, '站点截图', 'md') : (
                    <span className="text-[rgb(var(--muted))] italic">-</span>
                  )}
                </div>
              )
            }}
          </SkeletonSlot>
        </div>

        {/* 主题色（可编辑） */}
        <div className="flex items-center gap-1">
          <span className="text-[rgb(var(--muted))]">颜色:</span>
          <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-4 rounded" />}>
            {() => {
              if (!link) return null
              return link.editingColor ? (
                <div className="flex items-center gap-1">
                  <input
                    type="text"
                    value={getLocalValue(link.id!, 'color')}
                    onChange={e => onLocalInputChange(link.id!, 'color', e.target.value)}
                    placeholder="#1890ff"
                    className="w-20 px-2 py-1 text-xs rounded border border-[rgb(var(--border))] bg-[rgb(var(--bg))] focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary))]"
                  />
                  <button onClick={() => onSaveColor(link.id)} className="p-1 text-green-500 hover:bg-green-50 rounded">
                    <Check className="w-3 h-3" />
                  </button>
                  <button onClick={() => onCancelEditColor(link.id)} className="p-1 text-red-500 hover:bg-red-50 rounded">
                    <X className="w-3 h-3" />
                  </button>
                </div>
              ) : (
                <div
                  onClick={() => onEditColor(link.id)}
                  className="w-4 h-4 rounded border border-[rgb(var(--border))] cursor-pointer hover:scale-110 transition-transform"
                  style={{ backgroundColor: link.color || '#1890ff' }}
                  title={`${link.color} (点击编辑)`}
                />
              )
            }}
          </SkeletonSlot>
        </div>

        {/* 创建时间 */}
        <div className="text-[rgb(var(--muted))] ml-auto">
          <SkeletonSlot fallback={<SkeletonBlock className="h-3 w-12" />}>
            {() =>
              link?.createTime
                ? new Date(link.createTime).toLocaleDateString('zh-CN', { month: 'short', day: 'numeric' })
                : null
            }
          </SkeletonSlot>
        </div>
      </div>

      {/* 展开的申请文本（如果有） */}
      <SkeletonSlot fallback={null}>
        {() =>
          link?.applyText ? (
            <div className="mt-2 p-2 bg-[rgb(var(--muted))]/10 rounded text-xs">
              <div className="flex items-center gap-1 text-[rgb(var(--muted))] mb-1">
                <FileText className="w-3 h-3" />
                <span>申请原文:</span>
              </div>
              <pre className="whitespace-pre-wrap text-[rgb(var(--text))]/70 font-mono text-[10px]">
                {link.applyText.length > 200 ? link.applyText.slice(0, 200) + '...' : link.applyText}
              </pre>
            </div>
          ) : null
        }
      </SkeletonSlot>
    </div>
  )
}

export function LinkTable(props: LinkTableProps) {
  const { filteredList, loading, ...rowProps } = props
  const forceSkeleton = useSkeletonPreview()
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData: filteredList.length > 0,
    forceSkeleton
  })

  if (!showSkeleton && filteredList.length === 0) {
    return (
      <div className="text-center py-12 text-[rgb(var(--muted))]">
        暂无友链数据
      </div>
    )
  }

  return (
    <SkeletonScope active={showSkeleton}>
      <RefreshingContent refreshing={isRefreshing} className="space-y-2">
        {showSkeleton ? (
          <SkeletonGroup className="space-y-2" label="正在加载友链">
            {Array.from({ length: 5 }).map((_, i) => (
              <LinkRow key={`skeleton-${i}`} skeleton {...rowProps} />
            ))}
          </SkeletonGroup>
        ) : (
          filteredList.map(link => (
            <LinkRow key={link.id} link={link} {...rowProps} />
          ))
        )}
      </RefreshingContent>
    </SkeletonScope>
  )
}
