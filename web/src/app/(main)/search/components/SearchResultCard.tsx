'use client'

import { useMemo } from 'react'
import Link from 'next/link'
import type { SearchContentType, SearchResultItem } from '@/lib/api'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'

const CONTENT_TYPE_LABEL: Record<SearchContentType, string> = {
  BLOG: '博客',
  ESSAY: '随笔',
  PROJECT: '项目',
  DOC: '文档',
}

function escapeRegExp(text: string): string {
  return text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
}

/**
 * 把文本按关键词切段（忽略大小写），命中段标记为 match。
 * 只做纯文本切分，不拼 HTML，渲染时用 React 片段 + <mark>。
 */
export function splitByKeyword(text: string, keyword: string): Array<{ text: string; match: boolean }> {
  if (!text) return []
  const terms = Array.from(
    new Set(
      keyword
        .split(/\s+/)
        .map(term => term.trim())
        .filter(Boolean)
    )
  ).sort((a, b) => b.length - a.length)

  if (terms.length === 0) return [{ text, match: false }]

  const pattern = new RegExp(terms.map(escapeRegExp).join('|'), 'gi')
  const segments: Array<{ text: string; match: boolean }> = []
  let lastIndex = 0

  for (const match of text.matchAll(pattern)) {
    const index = match.index ?? 0
    if (index > lastIndex) {
      segments.push({ text: text.slice(lastIndex, index), match: false })
    }
    segments.push({ text: match[0], match: true })
    lastIndex = index + match[0].length
  }

  if (lastIndex < text.length) {
    segments.push({ text: text.slice(lastIndex), match: false })
  }

  return segments
}

function Highlight({ text, keyword }: { text: string; keyword: string }) {
  const segments = useMemo(() => splitByKeyword(text, keyword), [text, keyword])
  return (
    <>
      {segments.map((segment, index) =>
        segment.match ? (
          <mark
            key={index}
            className="bg-[rgb(var(--primary))]/20 text-[rgb(var(--primary))] rounded-sm px-0.5"
          >
            {segment.text}
          </mark>
        ) : (
          <span key={index}>{segment.text}</span>
        )
      )}
    </>
  )
}

function formatDate(value?: string): string {
  if (!value) return ''
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) return value.split('T')[0]
  return date.toLocaleDateString('zh-CN')
}

type SearchResultCardProps =
  | { skeleton: true; result?: never; query?: string }
  | { skeleton?: false; result: SearchResultItem; query: string }

const CARD_CLASS =
  'block rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] p-4 transition-none hover:bg-[rgb(var(--hover))]'

export function SearchResultCard(props: SearchResultCardProps) {
  const isSkeleton = props.skeleton === true
  const realResult: SearchResultItem | null = props.skeleton === true ? null : props.result
  const realQuery = props.skeleton === true ? '' : props.query

  const cardContent = (
    <>
      <div className="flex items-center gap-2 flex-wrap">
        <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-10 shrink-0" />}>
          {() => (
            <span className="shrink-0 inline-flex items-center px-1.5 py-0.5 rounded text-[10px] font-medium bg-[rgb(var(--primary))]/10 text-[rgb(var(--primary))]">
              {CONTENT_TYPE_LABEL[realResult!.contentType] || '内容'}
            </span>
          )}
        </SkeletonSlot>
        <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-2/3" />}>
          {() => (
            <span className="font-medium text-[rgb(var(--text))] break-words">
              <Highlight text={realResult!.title} keyword={realQuery} />
            </span>
          )}
        </SkeletonSlot>
        <SkeletonSlot fallback={null}>
          {() =>
            realResult!.external ? (
              <svg
                className="w-3 h-3 text-[rgb(var(--text-muted))] shrink-0"
                fill="none"
                stroke="currentColor"
                viewBox="0 0 24 24"
                aria-hidden="true"
              >
                <path
                  strokeLinecap="round"
                  strokeLinejoin="round"
                  strokeWidth={2}
                  d="M10 6H6a2 2 0 00-2 2v10a2 2 0 002 2h10a2 2 0 002-2v-4M14 4h6m0 0v6m0-6L10 14"
                />
              </svg>
            ) : null
          }
        </SkeletonSlot>
      </div>
      <SkeletonSlot
        fallback={
          <div className="mt-2 space-y-2">
            <SkeletonBlock className="h-4 w-full" />
            <SkeletonBlock className="h-4 w-4/5" />
          </div>
        }
      >
        {() => {
          const snippet = realResult!.snippet || realResult!.description || ''
          return snippet ? (
            <p className="mt-2 text-sm text-[rgb(var(--text-muted))] line-clamp-3 break-words">
              <Highlight text={snippet} keyword={realQuery} />
            </p>
          ) : null
        }}
      </SkeletonSlot>
      <SkeletonSlot fallback={<SkeletonBlock className="mt-2 h-3 w-20" />}>
        {() => {
          const date = formatDate(realResult!.updateTime)
          return date ? (
            <p className="mt-2 text-xs text-[rgb(var(--text-muted))]">{date}</p>
          ) : null
        }}
      </SkeletonSlot>
    </>
  )

  let card
  if (props.skeleton === true) {
    card = <div className={CARD_CLASS}>{cardContent}</div>
  } else if (props.result.external) {
    card = (
      <a
        href={props.result.url}
        target="_blank"
        rel="noopener noreferrer"
        className={CARD_CLASS}
      >
        {cardContent}
      </a>
    )
  } else {
    card = (
      <Link href={props.result.url} className={CARD_CLASS}>
        {cardContent}
      </Link>
    )
  }

  return (
    <SkeletonScope active={isSkeleton}>
      <li>{card}</li>
    </SkeletonScope>
  )
}
