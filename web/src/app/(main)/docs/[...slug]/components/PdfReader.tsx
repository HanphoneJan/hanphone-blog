'use client'

import { useEffect, useMemo, useRef, useState, type Dispatch, type SetStateAction } from 'react'
import { API_BASE_URL } from '@/lib/api'

export const PDF_MIN_ZOOM = 0.6
export const PDF_MAX_ZOOM = 2.5
export const PDF_ZOOM_STEP = 0.1

interface PdfReaderProps {
  /** 文档 docId，用于拼接同源文件流地址 */
  docId: string
  title: string
  /** 缩放倍数由详情页头部统一管理 */
  zoom: number
  onZoomChange: Dispatch<SetStateAction<number>>
  /** 通知头部显示总页数 */
  onPageCountChange?: (count: number | null) => void
}

interface PdfPageSize {
  width: number
  height: number
}

/**
 * 站内 PDF 阅读器（PDF.js + canvas 连续滚动）：
 * - 不再套浏览器自带 PDF 插件 iframe（深色工具条 + "file" 标题、内嵌滚动不可控）；
 * - 页面按容器宽度自适应铺开，跟着右侧阅读区正常滚动；
 * - 支持缩放、懒渲染与离屏释放，35 页文档也不会一次性占满内存。
 */
export default function PdfReader({
  docId,
  title,
  zoom,
  onZoomChange,
  onPageCountChange,
}: PdfReaderProps) {
  const fileUrl = useMemo(
    () => `${API_BASE_URL}/docs/${encodeURIComponent(docId)}/file`,
    [docId]
  )
  const [attempt, setAttempt] = useState(0)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [numPages, setNumPages] = useState(0)
  const [pageSizes, setPageSizes] = useState<PdfPageSize[]>([])
  const [containerWidth, setContainerWidth] = useState(0)
  const containerRef = useRef<HTMLDivElement>(null)
  const docRef = useRef<import('pdfjs-dist').PDFDocumentProxy | null>(null)
  const workerReadyRef = useRef(false)

  // 跟随右侧阅读区宽度变化（侧栏折叠 / 窗口缩放）
  useEffect(() => {
    const el = containerRef.current
    if (!el) return
    const update = (w: number) => {
      if (w > 0) setContainerWidth(Math.floor(w))
    }
    const measure = () => {
      const style = getComputedStyle(el)
      const w =
        el.clientWidth -
        parseFloat(style.paddingLeft || '0') -
        parseFloat(style.paddingRight || '0')
      update(w)
    }
    measure()
    const observer = new ResizeObserver((entries) => {
      const entry = entries[0]
      if (entry) update(entry.contentRect.width)
    })
    observer.observe(el)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    let cancelled = false
    let loadingTask: ReturnType<typeof import('pdfjs-dist')['getDocument']> | null = null

    async function load() {
      setLoading(true)
      setError(null)
      setNumPages(0)
      setPageSizes([])
      onPageCountChange?.(null)
      try {
        const pdfjs = await import('pdfjs-dist')
        if (!workerReadyRef.current) {
          pdfjs.GlobalWorkerOptions.workerSrc = '/pdf.worker.min.mjs'
          workerReadyRef.current = true
        }
        loadingTask = pdfjs.getDocument({ url: fileUrl })
        const pdf = await loadingTask.promise
        if (cancelled) {
          await pdf.destroy()
          return
        }
        const sizes: PdfPageSize[] = []
        for (let i = 1; i <= pdf.numPages; i++) {
          const page = await pdf.getPage(i)
          const viewport = page.getViewport({ scale: 1 })
          sizes.push({ width: viewport.width, height: viewport.height })
        }
        if (cancelled) {
          await pdf.destroy()
          return
        }
        if (docRef.current && docRef.current !== pdf) {
          docRef.current.destroy().catch(() => {})
        }
        docRef.current = pdf
        setNumPages(pdf.numPages)
        setPageSizes(sizes)
        onPageCountChange?.(pdf.numPages)
        setLoading(false)
      } catch (err) {
        if (cancelled) return
        console.error('PDF load failed:', err)
        setError(err instanceof Error ? err.message : '加载失败')
        setLoading(false)
      }
    }

    load()
    return () => {
      cancelled = true
      loadingTask?.destroy().catch(() => {})
    }
  }, [fileUrl, attempt])

  // 切文档/卸载时释放当前 PDFDocument
  useEffect(() => {
    return () => {
      docRef.current?.destroy().catch(() => {})
      docRef.current = null
    }
  }, [])

  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (!(e.ctrlKey || e.metaKey)) return
      if (e.key === '=' || e.key === '+') {
        e.preventDefault()
        onZoomChange((z) =>
          Math.min(PDF_MAX_ZOOM, Math.round((z + PDF_ZOOM_STEP) * 10) / 10)
        )
      } else if (e.key === '-') {
        e.preventDefault()
        onZoomChange((z) =>
          Math.max(PDF_MIN_ZOOM, Math.round((z - PDF_ZOOM_STEP) * 10) / 10)
        )
      } else if (e.key === '0') {
        e.preventDefault()
        onZoomChange(1)
      }
    }
    window.addEventListener('keydown', key)
    return () => window.removeEventListener('keydown', key)
  }, [onZoomChange])

  const pageWidth = Math.max(220, Math.round((containerWidth || 720) * zoom))

  return (
    <div className="w-full">
      <div
        ref={containerRef}
        className="rounded-xl bg-[rgb(var(--muted))]/30 px-2 py-4 sm:px-5 sm:py-6"
      >
        {loading && (
          <div className="space-y-3 py-2">
            <div className="mx-auto h-[520px] w-full max-w-full animate-pulse rounded-md bg-[rgb(var(--border))]/30" />
            <p className="text-center text-xs text-[rgb(var(--text-muted))]">
              正在加载 {title}…
            </p>
          </div>
        )}

        {!loading && error && (
          <div className="flex flex-col items-center justify-center gap-3 py-16 text-center">
            <p className="text-sm text-[rgb(var(--text-secondary))]">
              PDF 加载失败：{error}
            </p>
            <button
              type="button"
              onClick={() => setAttempt((n) => n + 1)}
              className="rounded-md bg-[rgb(var(--primary))] px-3 py-1.5 text-xs font-medium text-white hover:opacity-90"
            >
              重试
            </button>
          </div>
        )}

        {!loading && !error && docRef.current && (
          <div className="overflow-x-auto">
            <div className="mx-auto flex w-max min-w-full flex-col items-center gap-4">
              {Array.from({ length: numPages }, (_, index) => {
                const size = pageSizes[index] || pageSizes[0] || { width: 595, height: 842 }
                return (
                  <PdfPageCanvas
                    key={`${docId}-${pageSizes[index] ? 'ready' : 'base'}-${index}`}
                    docId={docId}
                    pdf={docRef.current!}
                    pageNumber={index + 1}
                    widthCss={pageWidth}
                    aspect={size.width / size.height}
                  />
                )
              })}
            </div>
          </div>
        )}
      </div>
    </div>
  )
}

interface PdfPageCanvasProps {
  docId: string
  pdf: import('pdfjs-dist').PDFDocumentProxy
  pageNumber: number
  widthCss: number
  aspect: number
}

/** 单页画布：进入视口附近才渲染，离开后释放 bitmap，避免长文档内存暴涨。 */
function PdfPageCanvas({ docId, pdf, pageNumber, widthCss, aspect }: PdfPageCanvasProps) {
  const wrapperRef = useRef<HTMLDivElement>(null)
  const canvasRef = useRef<HTMLCanvasElement>(null)
  const [near, setNear] = useState(false)
  const [rendered, setRendered] = useState(false)
  const [failed, setFailed] = useState(false)

  useEffect(() => {
    const el = wrapperRef.current
    if (!el) return
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          setNear(entry.isIntersecting)
        }
      },
      { root: null, rootMargin: '1000px 0px', threshold: 0 }
    )
    observer.observe(el)
    return () => observer.disconnect()
  }, [])

  useEffect(() => {
    if (near) {
      setRendered(false)
      setFailed(false)
    }
  }, [near])

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    let cancelled = false
    let renderTask: { cancel: () => void; promise: Promise<void> } | null = null

    if (!near) {
      // 离屏：释放画布内存，只保留占位高度
      canvas.width = 0
      canvas.height = 0
      setRendered(false)
      return
    }

    async function render() {
      const el = wrapperRef.current
      if (!el) return
      setRendered(false)
      setFailed(false)
      try {
        const page = await pdf.getPage(pageNumber)
        if (cancelled) return
        const base = page.getViewport({ scale: 1 })
        const dpr = Math.min(window.devicePixelRatio || 1, 2)
        let cssWidth = el.clientWidth || widthCss
        if (!cssWidth || cssWidth <= 0) cssWidth = widthCss
        let pixelWidth = Math.min(2800, Math.max(1, Math.round(cssWidth * dpr)))
        const scale = pixelWidth / base.width
        const viewport = page.getViewport({ scale })
        canvas.width = Math.floor(viewport.width)
        canvas.height = Math.floor(viewport.height)
        const ctx = canvas.getContext('2d', { alpha: false })
        if (!ctx) throw new Error('Canvas 不可用')
        ctx.fillStyle = '#ffffff'
        ctx.fillRect(0, 0, canvas.width, canvas.height)
        renderTask = page.render({
          canvasContext: ctx,
          canvas,
          viewport,
          intent: 'display',
        } as never)
        await renderTask.promise
        if (!cancelled) setRendered(true)
      } catch (err) {
        const name = (err as { name?: string })?.name
        if (cancelled || name === 'RenderingCancelledException') return
        console.error(`PDF page ${pageNumber} render failed:`, err)
        setFailed(true)
      }
    }

    render()
    return () => {
      cancelled = true
      try {
        renderTask?.cancel()
      } catch {
        // ignore
      }
    }
    // widthCss 变化（缩放/容器变化）时重渲染
  }, [near, pdf, pageNumber, widthCss])

  const cssWidth = widthCss
  const cssHeight = Math.round(cssWidth / aspect)

  return (
    <div
      ref={wrapperRef}
      className="relative shrink-0 overflow-hidden rounded-sm border border-black/5 bg-white shadow-sm"
      style={{ width: cssWidth, height: cssHeight }}
      data-pdf-page={pageNumber}
    >
      {!rendered && !failed && (
        <div className="flex h-full w-full items-center justify-center bg-white">
          <span className="text-xs text-neutral-400">第 {pageNumber} 页</span>
        </div>
      )}
      {failed && (
        <div className="flex h-full w-full items-center justify-center bg-white text-xs text-neutral-500">
          第 {pageNumber} 页渲染失败
        </div>
      )}
      <canvas
        ref={canvasRef}
        aria-label={`${docId} 第 ${pageNumber} 页`}
        className={`block h-full w-full ${rendered ? 'opacity-100' : 'opacity-0'}`}
      />
    </div>
  )
}
