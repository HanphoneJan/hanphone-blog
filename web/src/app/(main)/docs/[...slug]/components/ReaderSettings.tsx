'use client'

import { useEffect, useRef } from 'react'
import { Minus, Plus, RotateCcw } from 'lucide-react'

export type ReaderTheme = 'auto' | 'light' | 'sepia' | 'dark'
export type ReaderWidth = 'standard' | 'wide'

export interface ReaderPrefs {
  fontSize: number
  lineHeight: number
  theme: ReaderTheme
  width: ReaderWidth
}

export const DEFAULT_READER_PREFS: ReaderPrefs = {
  fontSize: 16,
  lineHeight: 1.75,
  theme: 'auto',
  width: 'standard',
}

export const READER_PREFS_KEY = 'doc-reader-prefs.v1'
export const MIN_FONT_SIZE = 13
export const MAX_FONT_SIZE = 24
export const LINE_HEIGHT_OPTIONS = [
  { value: 1.5, label: '紧凑' },
  { value: 1.75, label: '标准' },
  { value: 2, label: '宽松' },
] as const
const THEME_OPTIONS: { value: ReaderTheme; label: string }[] = [
  { value: 'auto', label: '跟随' },
  { value: 'light', label: '白' },
  { value: 'sepia', label: '护眼' },
  { value: 'dark', label: '夜间' },
]

export function loadReaderPrefs(): ReaderPrefs {
  if (typeof window === 'undefined') return DEFAULT_READER_PREFS
  try {
    const raw = window.localStorage.getItem(READER_PREFS_KEY)
    if (!raw) return DEFAULT_READER_PREFS
    const parsed = JSON.parse(raw) as Partial<ReaderPrefs>
    return {
      fontSize:
        typeof parsed.fontSize === 'number'
          ? Math.min(MAX_FONT_SIZE, Math.max(MIN_FONT_SIZE, parsed.fontSize))
          : DEFAULT_READER_PREFS.fontSize,
      lineHeight:
        typeof parsed.lineHeight === 'number' && parsed.lineHeight >= 1.2 && parsed.lineHeight <= 2.4
          ? parsed.lineHeight
          : DEFAULT_READER_PREFS.lineHeight,
      theme:
        parsed.theme === 'auto' ||
        parsed.theme === 'light' ||
        parsed.theme === 'sepia' ||
        parsed.theme === 'dark'
          ? parsed.theme
          : DEFAULT_READER_PREFS.theme,
      width: parsed.width === 'wide' ? 'wide' : 'standard',
    }
  } catch {
    return DEFAULT_READER_PREFS
  }
}

export function saveReaderPrefs(prefs: ReaderPrefs) {
  if (typeof window === 'undefined') return
  try {
    window.localStorage.setItem(READER_PREFS_KEY, JSON.stringify(prefs))
  } catch {
    // 忽略隐私模式/配额异常
  }
}

interface ReaderSettingsProps {
  prefs: ReaderPrefs
  onChange: (next: ReaderPrefs) => void
  onClose: () => void
}

/** 文字类文库阅读设置浮层：字号 / 行距 / 背景 / 正文宽度 */
export default function ReaderSettings({ prefs, onChange, onClose }: ReaderSettingsProps) {
  const ref = useRef<HTMLDivElement>(null)

  useEffect(() => {
    const onDown = (e: MouseEvent) => {
      if (ref.current && !ref.current.contains(e.target as Node)) onClose()
    }
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    document.addEventListener('mousedown', onDown)
    document.addEventListener('keydown', onKey)
    return () => {
      document.removeEventListener('mousedown', onDown)
      document.removeEventListener('keydown', onKey)
    }
  }, [onClose])

  const patch = (part: Partial<ReaderPrefs>) => onChange({ ...prefs, ...part })

  return (
    <div
      ref={ref}
      className="absolute right-0 top-[calc(100%+8px)] z-50 w-64 rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--bg))] p-3 text-sm shadow-lg"
      role="dialog"
      aria-label="阅读设置"
    >
      <div className="space-y-3">
        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-[rgb(var(--text-muted))]">字号</span>
          <div className="inline-flex items-center gap-1">
            <button
              type="button"
              onClick={() => patch({ fontSize: Math.max(MIN_FONT_SIZE, prefs.fontSize - 1) })}
              className="inline-flex h-7 w-7 items-center justify-center rounded-md text-[rgb(var(--text-secondary))] hover:bg-[rgb(var(--hover))] disabled:opacity-35"
              disabled={prefs.fontSize <= MIN_FONT_SIZE}
              aria-label="减小字号"
            >
              <Minus className="h-3.5 w-3.5" />
            </button>
            <span className="min-w-8 text-center text-xs tabular-nums text-[rgb(var(--text))]">
              {prefs.fontSize}
            </span>
            <button
              type="button"
              onClick={() => patch({ fontSize: Math.min(MAX_FONT_SIZE, prefs.fontSize + 1) })}
              className="inline-flex h-7 w-7 items-center justify-center rounded-md text-[rgb(var(--text-secondary))] hover:bg-[rgb(var(--hover))] disabled:opacity-35"
              disabled={prefs.fontSize >= MAX_FONT_SIZE}
              aria-label="增大字号"
            >
              <Plus className="h-3.5 w-3.5" />
            </button>
          </div>
        </div>

        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-[rgb(var(--text-muted))]">行距</span>
          <div className="inline-flex gap-1">
            {LINE_HEIGHT_OPTIONS.map((opt) => (
              <button
                key={opt.value}
                type="button"
                onClick={() => patch({ lineHeight: opt.value })}
                className={`rounded-md px-2 py-1 text-xs transition-colors ${
                  prefs.lineHeight === opt.value
                    ? 'bg-[rgb(var(--primary))] text-white'
                    : 'text-[rgb(var(--text-secondary))] hover:bg-[rgb(var(--hover))]'
                }`}
              >
                {opt.label}
              </button>
            ))}
          </div>
        </div>

        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-[rgb(var(--text-muted))]">背景</span>
          <div className="inline-flex gap-1">
            {THEME_OPTIONS.map((opt) => (
              <button
                key={opt.value}
                type="button"
                onClick={() => patch({ theme: opt.value })}
                className={`rounded-md px-2 py-1 text-xs transition-colors ${
                  prefs.theme === opt.value
                    ? 'bg-[rgb(var(--primary))] text-white'
                    : 'text-[rgb(var(--text-secondary))] hover:bg-[rgb(var(--hover))]'
                }`}
              >
                {opt.label}
              </button>
            ))}
          </div>
        </div>

        <div className="flex items-center justify-between gap-2">
          <span className="text-xs font-medium text-[rgb(var(--text-muted))]">宽度</span>
          <div className="inline-flex gap-1">
            {(
              [
                { value: 'standard', label: '标准' },
                { value: 'wide', label: '宽' },
              ] as const
            ).map((opt) => (
              <button
                key={opt.value}
                type="button"
                onClick={() => patch({ width: opt.value })}
                className={`rounded-md px-2 py-1 text-xs transition-colors ${
                  prefs.width === opt.value
                    ? 'bg-[rgb(var(--primary))] text-white'
                    : 'text-[rgb(var(--text-secondary))] hover:bg-[rgb(var(--hover))]'
                }`}
              >
                {opt.label}
              </button>
            ))}
          </div>
        </div>

        <div className="flex justify-end border-t border-[rgb(var(--border))] pt-2">
          <button
            type="button"
            onClick={() => onChange(DEFAULT_READER_PREFS)}
            className="inline-flex items-center gap-1 rounded-md px-2 py-1 text-xs text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))] hover:text-[rgb(var(--text))]"
          >
            <RotateCcw className="h-3 w-3" />
            恢复默认
          </button>
        </div>
      </div>
    </div>
  )
}
