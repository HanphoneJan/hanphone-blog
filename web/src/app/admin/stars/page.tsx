'use client'

import { useCallback, useEffect, useMemo, useState } from 'react'
import { Loader2, RefreshCw, Search, Pin, PinOff, Plus, X, Save, Star, ExternalLink } from 'lucide-react'
import apiClient from '@/lib/utils'
import { ENDPOINTS } from '@/lib/api'
import { API_CODE } from '@/lib/constants'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import {
  RefreshingContent,
  SkeletonScope,
  SkeletonSlot,
  resolveLoadingState,
} from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

interface AdminStar {
  id: number
  name: string
  fullName: string
  owner: string
  description: string
  url: string
  stars: number
  language: string | null
  topics: string[]
  updatedAt: string | null
  tags: string[]
  pinned: boolean
}

interface AdminStarsPayload {
  lastUpdated: string | null
  count: number
  repositories: AdminStar[]
}

interface StatusPayload {
  running: boolean
  lastFinishedAt: string | null
  starsCount?: number
  starsLastUpdated?: string | null
  opensourceCount?: number
  opensourceLastUpdated?: string | null
}

const PAGE_SIZE = 50

function formatDate(value: string | null | undefined): string {
  if (!value) return '—'
  const d = new Date(value)
  if (Number.isNaN(d.getTime())) return '—'
  return d.toLocaleString('zh-CN', { hour12: false })
}

export default function AdminStarsPage() {
  const [stars, setStars] = useState<AdminStar[]>([])
  const [lastUpdated, setLastUpdated] = useState<string | null>(null)
  const [status, setStatus] = useState<StatusPayload | null>(null)
  const [running, setRunning] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [message, setMessage] = useState('')
  const [query, setQuery] = useState('')
  const [page, setPage] = useState(0)
  const [tagDrafts, setTagDrafts] = useState<Record<number, string[]>>({})
  const [tagInputs, setTagInputs] = useState<Record<number, string>>({})
  const [savingTagsId, setSavingTagsId] = useState<number | null>(null)
  const [pinningId, setPinningId] = useState<number | null>(null)
  const [triggering, setTriggering] = useState(false)
  const forceSkeleton = useSkeletonPreview()
  const hasData = stars.length > 0
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData,
    forceSkeleton,
  })

  const loadStars = useCallback(async () => {
    try {
      setLoading(true)
      setError('')
      const res = await apiClient.get(ENDPOINTS.ADMIN.GITHUB_STARS)
      if (res.data.code === API_CODE.SUCCESS && res.data.data) {
        const payload = res.data.data as AdminStarsPayload
        setStars(Array.isArray(payload.repositories) ? payload.repositories : [])
        setLastUpdated(payload.lastUpdated ?? null)
      } else {
        setError(res.data.message || '获取 GitHub Stars 失败')
      }
    } catch (e) {
      console.error('获取 GitHub Stars 失败:', e)
      setError('获取 GitHub Stars 失败')
    } finally {
      setLoading(false)
    }
  }, [])

  const loadStatus = useCallback(async () => {
    try {
      const res = await apiClient.get(ENDPOINTS.ADMIN.GITHUB_STATUS)
      if (res.data.code === API_CODE.SUCCESS && res.data.data) {
        const payload = res.data.data as StatusPayload
        setStatus(payload)
        setRunning(Boolean(payload.running))
      }
    } catch (e) {
      console.error('获取采集状态失败:', e)
    }
  }, [])

  useEffect(() => {
    loadStars()
    loadStatus()
  }, [loadStars, loadStatus])

  // 采集进行中时每 2 秒轮询一次状态，结束后自动刷新列表
  useEffect(() => {
    if (!running) return
    const timer = window.setInterval(async () => {
      try {
        const res = await apiClient.get(ENDPOINTS.ADMIN.GITHUB_STATUS)
        if (res.data.code === API_CODE.SUCCESS && res.data.data) {
          const payload = res.data.data as StatusPayload
          setStatus(payload)
          if (!payload.running) {
            setRunning(false)
            setMessage('采集完成，列表已刷新')
            await loadStars()
          }
        }
      } catch (e) {
        console.error('轮询采集状态失败:', e)
      }
    }, 2000)
    return () => window.clearInterval(timer)
  }, [running, loadStars])

  const handleCollect = async () => {
    try {
      setTriggering(true)
      setMessage('')
      const res = await apiClient.post(ENDPOINTS.ADMIN.GITHUB_COLLECT)
      if (res.data.code === API_CODE.SUCCESS && res.data.data) {
        const started = Boolean(res.data.data.started)
        setRunning(Boolean(res.data.data.running) || started)
        setMessage(started ? '采集已在后台开始，完成后列表会自动刷新' : '采集正在进行中…')
      } else {
        setError(res.data.message || '触发采集失败')
      }
    } catch (e) {
      console.error('触发采集失败:', e)
      setError('触发采集失败')
    } finally {
      setTriggering(false)
    }
  }

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase()
    if (!q) return stars
    return stars.filter((star) => {
      const tags = tagDrafts[star.id] ?? star.tags
      return (
        star.name.toLowerCase().includes(q) ||
        star.fullName.toLowerCase().includes(q) ||
        star.description.toLowerCase().includes(q) ||
        tags.some((tag) => tag.toLowerCase().includes(q))
      )
    })
  }, [stars, query, tagDrafts])

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE))
  const safePage = Math.min(page, totalPages - 1)
  const pageRows = filtered.slice(safePage * PAGE_SIZE, (safePage + 1) * PAGE_SIZE)

  const updateDraft = (star: AdminStar, tags: string[]) => {
    setTagDrafts((prev) => ({ ...prev, [star.id]: tags }))
  }

  const addTag = (star: AdminStar) => {
    const raw = (tagInputs[star.id] ?? '').trim()
    if (!raw) return
    const current = tagDrafts[star.id] ?? star.tags
    if (current.includes(raw)) {
      setTagInputs((prev) => ({ ...prev, [star.id]: '' }))
      return
    }
    updateDraft(star, [...current, raw])
    setTagInputs((prev) => ({ ...prev, [star.id]: '' }))
  }

  const removeTag = (star: AdminStar, tag: string) => {
    const current = tagDrafts[star.id] ?? star.tags
    updateDraft(star, current.filter((t) => t !== tag))
  }

  const saveTags = async (star: AdminStar) => {
    const tags = tagDrafts[star.id] ?? star.tags
    try {
      setSavingTagsId(star.id)
      setError('')
      const res = await apiClient.put(ENDPOINTS.ADMIN.GITHUB_STAR_TAGS(star.id), { tags })
      if (res.data.code === API_CODE.SUCCESS) {
        setStars((prev) => prev.map((item) => (item.id === star.id ? { ...item, tags } : item)))
        setTagDrafts((prev) => {
          const next = { ...prev }
          delete next[star.id]
          return next
        })
        setMessage(`已保存 ${star.name} 的标签`)
      } else {
        setError(res.data.message || '保存标签失败')
      }
    } catch (e) {
      console.error('保存标签失败:', e)
      setError('保存标签失败')
    } finally {
      setSavingTagsId(null)
    }
  }

  const togglePinned = async (star: AdminStar) => {
    const nextPinned = !star.pinned
    try {
      setPinningId(star.id)
      setError('')
      const res = await apiClient.put(ENDPOINTS.ADMIN.GITHUB_STAR_PINNED(star.id), { pinned: nextPinned })
      if (res.data.code === API_CODE.SUCCESS) {
        setStars((prev) =>
          prev.map((item) => (item.id === star.id ? { ...item, pinned: nextPinned } : item)),
        )
      } else {
        setError(res.data.message || '保存置顶状态失败')
      }
    } catch (e) {
      console.error('保存置顶状态失败:', e)
      setError('保存置顶状态失败')
    } finally {
      setPinningId(null)
    }
  }

  const starRows: Array<{ key: string | number; star?: AdminStar }> = showSkeleton
    ? Array.from({ length: 5 }, (_, index) => ({ key: `skeleton-${index}` }))
    : pageRows.map(star => ({ key: star.id, star }))

  return (
    <div className="p-4 max-w-6xl mx-auto">
      <div className="flex flex-wrap items-center justify-between gap-3 mb-4">
        <div className="flex items-center gap-2">
          <Star className="w-5 h-5 text-[rgb(var(--primary))]" />
          <h1 className="text-xl font-bold text-[rgb(var(--text))]">Stars 管理</h1>
          <span className="text-xs text-[rgb(var(--text-muted))]">
            {stars.length} 个仓库 · stars 更新于 {formatDate(lastUpdated)}
            {status?.opensourceLastUpdated
              ? ` · 开源项目更新于 ${formatDate(status.opensourceLastUpdated)}`
              : ''}
          </span>
        </div>
        <button
          onClick={handleCollect}
          disabled={running || triggering}
          className="inline-flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm font-medium bg-[rgb(var(--primary))] text-white hover:bg-[rgb(var(--primary-hover))] disabled:opacity-60 transition-colors"
        >
          {running || triggering ? (
            <Loader2 className="w-4 h-4 animate-spin" />
          ) : (
            <RefreshCw className="w-4 h-4" />
          )}
          {running ? '采集中…' : '手动触发采集'}
        </button>
      </div>

      {(error || message) && (
        <div
          className={`mb-4 px-3 py-2 rounded-lg text-sm ${
            error
              ? 'bg-red-500/10 text-red-600 dark:text-red-400'
              : 'bg-green-500/10 text-green-600 dark:text-green-400'
          }`}
        >
          {error || message}
        </div>
      )}

      <div className="rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-4 mb-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="relative flex-1 min-w-[220px]">
            <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-[rgb(var(--text-muted))]" />
            <input
              type="text"
              value={query}
              onChange={(e) => {
                setQuery(e.target.value)
                setPage(0)
              }}
              placeholder="搜索仓库名称、描述或标签…"
              className="w-full pl-9 pr-3 py-2 rounded-lg text-sm bg-[rgb(var(--bg))] border border-[rgb(var(--border))] text-[rgb(var(--text))] outline-none focus:border-[rgb(var(--primary))]"
            />
          </div>
          <div className="text-xs text-[rgb(var(--text-muted))]">
            共 {filtered.length} 条 · 第 {safePage + 1} / {totalPages} 页
          </div>
        </div>
      </div>

      {!showSkeleton && pageRows.length === 0 ? (
        <div className="py-16 text-center text-sm text-[rgb(var(--text-muted))]">
          {stars.length === 0 ? '暂无数据，请先点击「手动触发采集」' : '没有找到匹配的仓库'}
        </div>
      ) : (
        <RefreshingContent refreshing={isRefreshing}>
          <SkeletonScope active={showSkeleton}>
            <div
              className="space-y-3"
              role={showSkeleton ? 'status' : undefined}
              aria-busy={showSkeleton || undefined}
              aria-label={showSkeleton ? '仓库列表加载中' : undefined}
            >
              {starRows.map(row => (
                <div
                  key={row.key}
                  className="rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-3"
                >
                  <div className="flex flex-wrap items-start justify-between gap-2">
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-2">
                        <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-44 max-w-full" />}>
                          {() => (
                            <a
                              href={row.star!.url}
                              target="_blank"
                              rel="noopener noreferrer"
                              className="inline-flex items-center gap-1 text-sm font-semibold text-[rgb(var(--text))] hover:text-[rgb(var(--primary))]"
                            >
                              {row.star!.fullName}
                              <ExternalLink className="w-3 h-3" />
                            </a>
                          )}
                        </SkeletonSlot>
                        <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-14 rounded" />}>
                          {() =>
                            row.star!.language ? (
                              <span className="text-xs px-1.5 py-0.5 rounded bg-[rgb(var(--hover))] text-[rgb(var(--text-muted))]">
                                {row.star!.language}
                              </span>
                            ) : null
                          }
                        </SkeletonSlot>
                        <SkeletonSlot fallback={<SkeletonBlock className="h-3 w-12" />}>
                          {() => (
                            <span className="text-xs text-[rgb(var(--text-muted))]">
                              ★ {row.star!.stars?.toLocaleString() ?? 0}
                            </span>
                          )}
                        </SkeletonSlot>
                      </div>
                      <SkeletonSlot
                        fallback={
                          <div className="mt-1 space-y-1.5">
                            <SkeletonBlock className="h-3 w-full max-w-xl" />
                            <SkeletonBlock className="h-3 w-2/3 max-w-md" />
                          </div>
                        }
                      >
                        {() =>
                          row.star!.description ? (
                            <p className="mt-1 text-xs text-[rgb(var(--text-muted))] line-clamp-2">
                              {row.star!.description}
                            </p>
                          ) : null
                        }
                      </SkeletonSlot>
                    </div>
                    <SkeletonSlot
                      fallback={<SkeletonBlock className="h-6 w-16 rounded-md shrink-0" />}
                    >
                      {() => (
                        <button
                          onClick={() => togglePinned(row.star!)}
                          disabled={pinningId === row.star!.id}
                          className={`inline-flex items-center gap-1 px-2 py-1 rounded-md text-xs border transition-colors disabled:opacity-60 ${
                            row.star!.pinned
                              ? 'border-[rgb(var(--primary))] text-[rgb(var(--primary))] bg-[rgb(var(--hover))]'
                              : 'border-[rgb(var(--border))] text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))]'
                          }`}
                          title={row.star!.pinned ? '取消置顶' : '置顶'}
                        >
                          {pinningId === row.star!.id ? (
                            <Loader2 className="w-3 h-3 animate-spin" />
                          ) : row.star!.pinned ? (
                            <Pin className="w-3 h-3" />
                          ) : (
                            <PinOff className="w-3 h-3" />
                          )}
                          {row.star!.pinned ? '已置顶' : '置顶'}
                        </button>
                      )}
                    </SkeletonSlot>
                  </div>

                  <div className="mt-2 flex flex-wrap items-center gap-1.5">
                    <SkeletonSlot
                      fallback={
                        <>
                          <SkeletonBlock className="h-5 w-16 rounded-full" />
                          <SkeletonBlock className="h-5 w-20 rounded-full" />
                          <SkeletonBlock className="h-5 w-14 rounded-full" />
                          <SkeletonBlock className="h-6 w-32 rounded-md" />
                          <SkeletonBlock className="h-6 w-6 rounded-md" />
                        </>
                      }
                    >
                      {() => {
                        const star = row.star!
                        const draft = tagDrafts[star.id] ?? star.tags
                        const dirty =
                          draft.length !== star.tags.length ||
                          draft.some((tag, index) => tag !== star.tags[index])
                        return (
                          <>
                            {draft.map(tag => (
                              <span
                                key={tag}
                                className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs bg-[rgb(var(--hover))] text-[rgb(var(--text))]"
                              >
                                {tag}
                                <button
                                  onClick={() => removeTag(star, tag)}
                                  className="text-[rgb(var(--text-muted))] hover:text-red-500"
                                  title="移除标签"
                                >
                                  <X className="w-3 h-3" />
                                </button>
                              </span>
                            ))}
                            <div className="inline-flex items-center gap-1">
                              <input
                                type="text"
                                value={tagInputs[star.id] ?? ''}
                                onChange={e =>
                                  setTagInputs(prev => ({ ...prev, [star.id]: e.target.value }))
                                }
                                onKeyDown={e => {
                                  if (e.key === 'Enter') {
                                    e.preventDefault()
                                    addTag(star)
                                  }
                                }}
                                placeholder="新标签，回车添加"
                                className="w-32 px-2 py-0.5 rounded-md text-xs bg-[rgb(var(--bg))] border border-[rgb(var(--border))] text-[rgb(var(--text))] outline-none focus:border-[rgb(var(--primary))]"
                              />
                              <button
                                onClick={() => addTag(star)}
                                className="inline-flex items-center justify-center w-6 h-6 rounded-md border border-[rgb(var(--border))] text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))]"
                                title="添加标签"
                              >
                                <Plus className="w-3 h-3" />
                              </button>
                            </div>
                            {dirty && (
                              <button
                                onClick={() => saveTags(star)}
                                disabled={savingTagsId === star.id}
                                className="inline-flex items-center gap-1 px-2 py-1 rounded-md text-xs font-medium bg-[rgb(var(--primary))] text-white hover:bg-[rgb(var(--primary-hover))] disabled:opacity-60"
                              >
                                {savingTagsId === star.id ? (
                                  <Loader2 className="w-3 h-3 animate-spin" />
                                ) : (
                                  <Save className="w-3 h-3" />
                                )}
                                保存标签
                              </button>
                            )}
                          </>
                        )
                      }}
                    </SkeletonSlot>
                  </div>
                </div>
              ))}
            </div>
          </SkeletonScope>
        </RefreshingContent>
      )}

      {!showSkeleton && totalPages > 1 && (
        <div className="mt-4 flex items-center justify-center gap-2">
          <button
            onClick={() => setPage(Math.max(0, safePage - 1))}
            disabled={safePage === 0}
            className="px-3 py-1.5 rounded-lg text-sm border border-[rgb(var(--border))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] disabled:opacity-40"
          >
            上一页
          </button>
          <span className="text-xs text-[rgb(var(--text-muted))]">
            {safePage + 1} / {totalPages}
          </span>
          <button
            onClick={() => setPage(Math.min(totalPages - 1, safePage + 1))}
            disabled={safePage >= totalPages - 1}
            className="px-3 py-1.5 rounded-lg text-sm border border-[rgb(var(--border))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] disabled:opacity-40"
          >
            下一页
          </button>
        </div>
      )}
    </div>
  )
}
