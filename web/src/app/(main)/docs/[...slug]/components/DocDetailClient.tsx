'use client'

// 同一组件骨架模式：沿用真实侧边栏/文章容器，头部与正文叶子通过 SkeletonSlot 切换占位块。

import '../doc-detail.css'
import { useState, useEffect, useRef, useMemo, type CSSProperties } from 'react'
import { motion, AnimatePresence, type Variants } from 'framer-motion'
import Link from 'next/link'
import { ChevronLeft, ChevronRight, List, X, FileText, FileCode, FileJson, File, BookOpen, Folder, FolderOpen, Download, Minus, Plus, Maximize2, ExternalLink } from 'lucide-react'
import DOMPurify from 'dompurify'
import { buildDocPrettyPath, type DocMeta, type DocData } from '../../lib/docLoader'
import PdfReader, { PDF_MAX_ZOOM, PDF_MIN_ZOOM, PDF_ZOOM_STEP } from './PdfReader'
import ReaderSettings, {
  DEFAULT_READER_PREFS,
  loadReaderPrefs,
  saveReaderPrefs,
  type ReaderPrefs,
} from './ReaderSettings'
import ModalOverlay from '@/components/shared/ModalOverlay'
import BgOverlay from '@/app/(main)/components/BgOverlay'
import BookmarkButton from '@/components/BookmarkButton'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

import { Z_INDEX } from '@/lib/constants'
import { API_BASE_URL } from '@/lib/api'
// 动画变体定义
const pageVariants: Variants = {
  hidden: { opacity: 0 },
  visible: {
    opacity: 1,
    transition: { duration: 0.3 }
  }
}

const mobileSidebarVariants: Variants = {
  hidden: { x: '-100%', opacity: 0 },
  visible: {
    x: 0,
    opacity: 1,
    transition: {
      type: 'spring',
      damping: 25,
      stiffness: 200
    }
  },
  exit: {
    x: '-100%',
    opacity: 0,
    transition: { duration: 0.2 }
  }
}

const desktopSidebarVariants: Variants = {
  hidden: { opacity: 0, x: -20 },
  visible: {
    opacity: 1,
    x: 0,
    transition: {
      duration: 0.4,
      ease: [0.25, 0.1, 0.25, 1]
    }
  }
}

const contentVariants: Variants = {
  hidden: { opacity: 0, y: 20 },
  visible: {
    opacity: 1,
    y: 0,
    transition: {
      duration: 0.5,
      ease: [0.25, 0.1, 0.25, 1]
    }
  }
}

const headerVariants: Variants = {
  hidden: { opacity: 0, y: -20 },
  visible: {
    opacity: 1,
    y: 0,
    transition: {
      duration: 0.4,
      delay: 0.1
    }
  }
}

const fabVariants: Variants = {
  hidden: { scale: 0, opacity: 0 },
  visible: {
    scale: 1,
    opacity: 1,
    transition: {
      type: 'spring',
      stiffness: 400,
      damping: 15
    }
  },
  exit: {
    scale: 0,
    opacity: 0,
    transition: { duration: 0.2 }
  }
}

const treeItemVariants = {
  hidden: { opacity: 0, x: -10 },
  visible: {
    opacity: 1,
    x: 0,
    transition: { duration: 0.2 }
  }
}

// ============ 类型定义 ============

const typeIcons: Record<string, React.ElementType> = {
  '.docx': FileText,
  '.pdf': File,
  '.md': FileCode,
  '.html': FileJson,
  docx: FileText,
  pdf: File,
  md: FileCode,
  html: FileJson,
}

const DETAIL_SIDEBAR_SKELETON_ROWS: { depth: number; folder: boolean; width: string }[] = [
  { depth: 0, folder: true, width: 'w-24' },
  { depth: 1, folder: false, width: 'w-28' },
  { depth: 1, folder: false, width: 'w-20' },
  { depth: 1, folder: false, width: 'w-24' },
  { depth: 0, folder: true, width: 'w-20' },
  { depth: 0, folder: true, width: 'w-16' },
]

// ============ 树节点类型 ============

interface TreeNode {
  name: string
  path: string
  isFolder: boolean
  doc?: DocMeta
  children: TreeNode[]
}

// ============ 构建树（与 DocsClient 一致） ============

function buildTree(docs: DocMeta[]): TreeNode {
  const root: TreeNode = { name: '文库', path: '', isFolder: true, children: [] }

  for (const doc of docs) {
    const parts = doc.filename.split('/')
    let current = root
    for (let i = 0; i < parts.length - 1; i++) {
      const folderName = parts[i]
      const folderPath = parts.slice(0, i + 1).join('/')
      let child = current.children.find(c => c.isFolder && c.name === folderName)
      if (!child) {
        child = { name: folderName, path: folderPath, isFolder: true, children: [] }
        current.children.push(child)
      }
      current = child
    }
    const fileName = parts[parts.length - 1]
    current.children.push({
      name: fileName,
      path: doc.filename,
      isFolder: false,
      doc,
      children: [],
    })
  }

  return root
}

function sortChildren(children: TreeNode[]): TreeNode[] {
  return [...children].sort((a, b) => {
    if (a.isFolder && !b.isFolder) return -1
    if (!a.isFolder && b.isFolder) return 1
    return a.name.localeCompare(b.name)
  })
}

// 获取文件所在文件夹路径
function getDocFolderPaths(filename: string): string[] {
  const parts = filename.split('/')
  if (parts.length <= 1) return []
  return parts.slice(0, -1)
}

// ============ 侧边栏树组件 ============

function SidebarTree({
  node,
  currentMeta,
  expandedFolders,
  onToggleFolder,
  closeSidebar,
  depth,
}: {
  node: TreeNode
  currentMeta?: DocMeta
  expandedFolders: Set<string>
  onToggleFolder: (path: string) => void
  closeSidebar: () => void
  depth: number
}) {
  const sorted = sortChildren(node.children)

  return (
    <motion.div
      initial="hidden"
      animate="visible"
      variants={{
        visible: {
          transition: {
            staggerChildren: 0.03
          }
        }
      }}
    >
      {sorted.map((child) => {
        if (child.isFolder) {
          const expanded = expandedFolders.has(child.path)
          return (
            <motion.div key={child.path} variants={treeItemVariants}>
              <motion.button
                onClick={() => onToggleFolder(child.path)}
                className="doc-sidebar-item w-full text-left"
                style={{ paddingLeft: `${depth * 12 + 12}px` }}
                whileHover={{ x: 3 }}
                transition={{ duration: 0.2 }}
              >
                <motion.div
                  animate={{ rotate: expanded ? 90 : 0 }}
                  transition={{ duration: 0.2 }}
                >
                  <ChevronRight className="w-3 h-3 text-[rgb(var(--text-muted))] shrink-0" />
                </motion.div>
                <AnimatePresence mode="wait">
                  {expanded ? (
                    <motion.div
                      key="open"
                      initial={{ scale: 0.8, opacity: 0 }}
                      animate={{ scale: 1, opacity: 1 }}
                      exit={{ scale: 0.8, opacity: 0 }}
                      transition={{ duration: 0.15 }}
                    >
                      <FolderOpen className="w-3.5 h-3.5 text-[rgb(var(--primary))] shrink-0" />
                    </motion.div>
                  ) : (
                    <motion.div
                      key="closed"
                      initial={{ scale: 0.8, opacity: 0 }}
                      animate={{ scale: 1, opacity: 1 }}
                      exit={{ scale: 0.8, opacity: 0 }}
                      transition={{ duration: 0.15 }}
                    >
                      <Folder className="w-3.5 h-3.5 text-[rgb(var(--text-muted))] shrink-0" />
                    </motion.div>
                  )}
                </AnimatePresence>
                <span className="truncate">{child.name}</span>
              </motion.button>
              <AnimatePresence>
                {expanded && (
                  <motion.div
                    initial={{ opacity: 0, height: 0 }}
                    animate={{ opacity: 1, height: 'auto' }}
                    exit={{ opacity: 0, height: 0 }}
                    transition={{ duration: 0.25, ease: 'easeOut' }}
                  >
                    <SidebarTree
                      node={child}
                      currentMeta={currentMeta}
                      expandedFolders={expandedFolders}
                      onToggleFolder={onToggleFolder}
                      closeSidebar={closeSidebar}
                      depth={depth + 1}
                    />
                  </motion.div>
                )}
              </AnimatePresence>
            </motion.div>
          )
        }

        // 文件节点
        const doc = child.doc!
        const isActive = doc.id === currentMeta?.id || doc.docId === currentMeta?.docId
        const DIcon = typeIcons[doc.type] || FileText
        const nameWithoutExt = doc.filename.split('/').pop()?.replace(/\.[^.]+$/, '') || doc.title
        const docLink = buildDocPrettyPath(doc)

        return (
          <motion.div key={doc.id} variants={treeItemVariants}>
            <a
              href={docLink}
              className={`doc-sidebar-item ${isActive ? 'active' : ''}`}
              style={{ paddingLeft: `${depth * 12 + 12}px` }}
              onClick={closeSidebar}
            >
              <span className="w-3 shrink-0" />
              <DIcon className={`w-3.5 h-3.5 shrink-0 ${isActive ? '' : 'doc-sidebar-icon'}`} />
              <span className="truncate">{nameWithoutExt}</span>
            </a>
          </motion.div>
        )
      })}
    </motion.div>
  )
}

// ============ 组件 ============

interface DocDetailClientProps {
  docId: string
  docList: DocMeta[]
  initialDoc?: DocData | null
}

export default function DocDetailClient({ docId, docList, initialDoc }: DocDetailClientProps) {
  const [doc, setDoc] = useState<DocData | null>(initialDoc || null)
  const [loading, setLoading] = useState(!initialDoc)
  const [sidebarOpen, setSidebarOpen] = useState(false)
  const [expandedFolders, setExpandedFolders] = useState<Set<string>>(new Set())
  const contentRef = useRef<HTMLDivElement>(null)
  const scrollDirRef = useRef<'up' | 'down'>('up')
  const [fabVisible, setFabVisible] = useState(true)
  const [pdfZoom, setPdfZoom] = useState(1)
  const [pdfPageCount, setPdfPageCount] = useState<number | null>(null)
  const [pdfCurrentPage, setPdfCurrentPage] = useState(1)
  const [pdfPageInput, setPdfPageInput] = useState('1')
  const [readerPrefs, setReaderPrefs] = useState<ReaderPrefs>(DEFAULT_READER_PREFS)
  const [settingsOpen, setSettingsOpen] = useState(false)
  const [readProgress, setReadProgress] = useState(0)
  const restoredForRef = useRef<string>('')
  const saveTimerRef = useRef<ReturnType<typeof setTimeout> | null>(null)
  const fileDocIdRef = useRef<string>('')
  const isPdfRef = useRef(false)
  const lastPdfPageRef = useRef(1)
  const forceSkeleton = useSkeletonPreview()
  const showSkeleton = forceSkeleton || loading

  // 阅读偏好只在客户端读取，避免 SSR 水合不一致
  useEffect(() => {
    setReaderPrefs(loadReaderPrefs())
  }, [])
  useEffect(() => {
    saveReaderPrefs(readerPrefs)
  }, [readerPrefs])

  // 切换文档时重置阅读区滚动
  // Next.js 路由只重置 window 滚动，不会重置内部 overflow-y-auto 容器
  useEffect(() => {
    contentRef.current?.scrollTo({ top: 0, left: 0 })
  }, [docId])

  const tree = useMemo(() => buildTree(docList), [docList])

  // 获取当前文件的 meta
  const currentMeta = useMemo(() => docList.find(d => {
    if (d.id === docId) return true
    if (d.docId === docId) return true
    const nameWithoutExt = d.filename.replace(/\.[^.]+$/, '')
    const decodedId = decodeURIComponent(docId)
    return nameWithoutExt === docId || nameWithoutExt === decodedId
  }), [docList, docId])

  const currentType = (doc?.meta.type || currentMeta?.type || '').replace(/^\./, '')
  const isPdf = currentType === 'pdf'
  const isHtmlDoc = currentType === 'html' || currentType === 'htm'
  const fileDocId = currentMeta?.docId || doc?.meta.docId || currentMeta?.id || doc?.meta.id || docId
  const apiFileUrl = `${API_BASE_URL}/docs/${encodeURIComponent(fileDocId)}/file`
  const apiHtmlUrl = `${API_BASE_URL}/docs/${encodeURIComponent(fileDocId)}/html`

  useEffect(() => {
    fileDocIdRef.current = fileDocId
    isPdfRef.current = isPdf
  }, [fileDocId, isPdf])

  // 客户端清洗 HTML 内容（服务端 SSR 跳过了 jsdom 清洗，由这里补齐）
  const sanitizedHtml = useMemo(() => {
    if (!doc?.html) return ''
    return DOMPurify.sanitize(doc.html, { USE_PROFILES: { html: true } })
  }, [doc?.html])

  // 初始化：展开当前文件所在的所有父文件夹
  useEffect(() => {
    if (currentMeta) {
      const folderPaths = getDocFolderPaths(currentMeta.filename)
      const pathSet = new Set<string>()
      let accum = ''
      for (const segment of folderPaths) {
        accum = accum ? `${accum}/${segment}` : segment
        pathSet.add(accum)
      }
      setExpandedFolders(pathSet)
    }
  }, [currentMeta])

  // 通过 API 获取文件内容（仅当 SSR 未提供时作为回退）
  useEffect(() => {
    if (initialDoc) return
    fetch(`${API_BASE_URL}/docs/${encodeURIComponent(docId)}`)
      .then(res => {
        if (!res.ok) throw new Error('Not found')
        return res.json()
      })
      .then(data => {
        setDoc(data)
        setLoading(false)
      })
      .catch(() => setLoading(false))
  }, [docId, initialDoc])

  const closeSidebar = () => setSidebarOpen(false)
  const handleContentClick = () => {
    if (sidebarOpen) closeSidebar()
  }

  const toggleFolder = (folderPath: string) => {
    setExpandedFolders(prev => {
      const next = new Set(prev)
      if (next.has(folderPath)) next.delete(folderPath)
      else next.add(folderPath)
      return next
    })
  }

  // 基于滚动方向自动显示/隐藏移动端 FAB，同时记录阅读进度与 PDF 当前页
  useEffect(() => {
    let lastY = 0
    let ticking = false
    const el = contentRef.current
    if (!el) return

    const onScroll = () => {
      if (ticking) return
      ticking = true
      requestAnimationFrame(() => {
        const y = el.scrollTop
        const dir = y > lastY + 5 ? 'down' : y < lastY - 5 ? 'up' : scrollDirRef.current
        scrollDirRef.current = dir
        setFabVisible(dir === 'up')
        lastY = y

        const max = el.scrollHeight - el.clientHeight
        const percent = max > 0 ? Math.min(100, Math.max(0, (y / max) * 100)) : 0
        setReadProgress(percent)

        let currentPage = 1
        if (isPdfRef.current) {
          const rect = el.getBoundingClientRect()
          const pages = el.querySelectorAll<HTMLElement>('[data-pdf-page]')
          for (const pageEl of pages) {
            if (pageEl.getBoundingClientRect().top <= rect.top + 140) {
              currentPage = Number(pageEl.dataset.pdfPage) || currentPage
            } else {
              break
            }
          }
          if (lastPdfPageRef.current !== currentPage) {
            lastPdfPageRef.current = currentPage
            setPdfCurrentPage(currentPage)
            setPdfPageInput(String(currentPage))
          }
        }

        const key = fileDocIdRef.current
        if (saveTimerRef.current) clearTimeout(saveTimerRef.current)
        saveTimerRef.current = setTimeout(() => {
          try {
            window.localStorage.setItem(
              `doc-reader-progress.v1:${key}`,
              JSON.stringify({ scrollTop: y, percent: percent / 100, page: currentPage })
            )
          } catch {
            // 忽略存储异常
          }
        }, 200)
        ticking = false
      })
    }
    el.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      el.removeEventListener('scroll', onScroll)
      if (saveTimerRef.current) clearTimeout(saveTimerRef.current)
    }
  }, [])

  // 切换文档时重置阅读器状态
  useEffect(() => {
    setPdfZoom(1)
    setPdfPageCount(null)
    setPdfCurrentPage(1)
    setPdfPageInput('1')
    setReadProgress(0)
    setSettingsOpen(false)
    restoredForRef.current = ''
    lastPdfPageRef.current = 1
  }, [fileDocId])

  // 内容就绪后恢复上次阅读位置
  useEffect(() => {
    if (isHtmlDoc) return
    const el = contentRef.current
    if (!el) return
    if (!isPdf && !doc?.html) return
    if (isPdf && pdfPageCount == null) return
    if (restoredForRef.current === fileDocId) return
    let saved: { scrollTop?: number; percent?: number; page?: number } | null = null
    try {
      const raw = window.localStorage.getItem(`doc-reader-progress.v1:${fileDocId}`)
      saved = raw ? JSON.parse(raw) : null
    } catch {
      saved = null
    }
    restoredForRef.current = fileDocId
    if (!saved) return
    requestAnimationFrame(() => {
      const c = contentRef.current
      if (!c) return
      if (isPdf && typeof saved?.page === 'number' && saved.page > 1) {
        const pageEl = c.querySelector<HTMLElement>(`[data-pdf-page="${saved.page}"]`)
        if (pageEl) {
          const top =
            pageEl.getBoundingClientRect().top -
            c.getBoundingClientRect().top +
            c.scrollTop -
            16
          c.scrollTop = Math.max(0, top)
          return
        }
      }
      if (typeof saved?.scrollTop === 'number' && saved.scrollTop > 0) {
        c.scrollTop = saved.scrollTop
      } else if (typeof saved?.percent === 'number' && saved.percent > 0) {
        c.scrollTop = Math.round((c.scrollHeight - c.clientHeight) * saved.percent)
      }
    })
  }, [fileDocId, doc?.html, pdfPageCount, isPdf, isHtmlDoc])

  const jumpToPdfPage = (page: number) => {
    if (!isPdf || !pdfPageCount) return
    const targetPage = Math.min(pdfPageCount, Math.max(1, page))
    const el = contentRef.current
    const pageEl = el?.querySelector<HTMLElement>(`[data-pdf-page="${targetPage}"]`)
    if (el && pageEl) {
      const top =
        pageEl.getBoundingClientRect().top -
        el.getBoundingClientRect().top +
        el.scrollTop -
        16
      el.scrollTo({ top: Math.max(0, top), behavior: 'smooth' })
    }
    setPdfCurrentPage(targetPage)
    setPdfPageInput(String(targetPage))
  }

  if (!doc && !showSkeleton) {
    return (
      <div className="flex-1 flex items-center justify-center text-[rgb(var(--text-muted))]">
        <p>文件未找到</p>
      </div>
    )
  }

  const sidebarContent = (
    <nav className="p-3 space-y-0.5">
      <SkeletonSlot
        fallback={
          <>
            {DETAIL_SIDEBAR_SKELETON_ROWS.map((row, index) => (
              <div
                key={index}
                className="doc-sidebar-item min-h-9"
                style={{ paddingLeft: `${row.depth * 12 + 12}px` }}
              >
                {row.folder ? (
                  <>
                    <SkeletonBlock className="w-3 h-3 shrink-0" />
                    <SkeletonBlock className="w-3.5 h-3.5 shrink-0" />
                  </>
                ) : (
                  <>
                    <span className="w-3 shrink-0" />
                    <SkeletonBlock className="w-3.5 h-3.5 shrink-0" />
                  </>
                )}
                <SkeletonBlock className={`h-4 ${row.width} max-w-full`} />
              </div>
            ))}
          </>
        }
      >
        {() => (
          <SidebarTree
            node={tree}
            currentMeta={currentMeta}
            expandedFolders={expandedFolders}
            onToggleFolder={toggleFolder}
            closeSidebar={closeSidebar}
            depth={0}
          />
        )}
      </SkeletonSlot>
    </nav>
  )

  return (
    <SkeletonScope active={showSkeleton}>
      <motion.div
        className="flex flex-col"
        style={{ height: 'calc(100dvh - 56px)' }}
        variants={pageVariants}
        initial={showSkeleton ? 'visible' : 'hidden'}
        animate="visible"
      >
        <BgOverlay opacity={0.5} />
        {/* 移动端遮罩 */}
        <AnimatePresence>
          {sidebarOpen && !showSkeleton && (
            <ModalOverlay className="lg:hidden" onClick={closeSidebar} zIndex={40} />
          )}
        </AnimatePresence>

        {/* 移动端侧边栏 */}
        <AnimatePresence>
          {sidebarOpen && !showSkeleton && (
            <motion.aside
              className="
                fixed top-0 left-0 z-50 w-72 h-full overflow-y-auto
                bg-[rgb(var(--bg))] border-r border-[rgb(var(--border))]
                lg:hidden
              "
              variants={mobileSidebarVariants}
              initial="hidden"
              animate="visible"
              exit="exit"
            >
              <div className="sticky top-0 z-10 bg-[rgb(var(--bg))] border-b border-[rgb(var(--border))] px-4 py-3 flex items-center justify-between">
                <div className="flex items-center gap-2 font-semibold text-[rgb(var(--text))]">
                  <BookOpen className="w-4 h-4 text-[rgb(var(--primary))]" />
                  文库
                </div>
                <motion.button
                  onClick={closeSidebar}
                  className="p-1.5 rounded-lg hover:bg-[rgb(var(--hover))] text-[rgb(var(--text-muted))]"
                  whileHover={{ scale: 1.1, rotate: 90 }}
                  whileTap={{ scale: 0.95 }}
                  transition={{ duration: 0.2 }}
                >
                  <X className="w-5 h-5" />
                </motion.button>
              </div>
              {sidebarContent}
            </motion.aside>
          )}
        </AnimatePresence>

        {/* 移动端打开侧边栏按钮 - 滚动时自动隐藏 */}
        <AnimatePresence>
          {fabVisible && !showSkeleton && (
            <motion.button
              onClick={() => setSidebarOpen(true)}
              className="fixed bottom-6 left-6 lg:hidden rounded-full flex items-center justify-center shadow-lg"
              variants={fabVariants}
              initial="hidden"
              animate="visible"
              exit="exit"
              style={{
                zIndex: Z_INDEX.LIVE2D,
                background: 'rgb(var(--card))',
                width: '48px',
                height: '48px',
                padding: 0,
              }}
              whileHover={{ scale: 1.1 }}
              whileTap={{ scale: 0.9 }}
              aria-label="打开文件目录"
            >
              <List className="w-5 h-5 text-[rgb(var(--text))]" />
            </motion.button>
          )}
        </AnimatePresence>

        {/* 主体内容区 */}
        <main
          className="flex-1 w-full relative z-30 overflow-hidden"
          role={showSkeleton ? 'status' : undefined}
          aria-busy={showSkeleton || undefined}
          aria-label={showSkeleton ? '正在加载文档' : undefined}
        >
          <div className="grid grid-cols-1 lg:grid-cols-[280px_1fr] gap-0 h-full">
            {/* 左侧：文件树（桌面端固定侧边栏） */}
            <motion.aside
              className="hidden lg:flex flex-col h-full overflow-y-auto scrollbar-thin border-r border-[rgb(var(--border))] py-6"
              variants={desktopSidebarVariants}
              initial={showSkeleton ? 'visible' : 'hidden'}
              animate="visible"
            >
              <div className="px-4">
                <motion.div
                  whileHover={showSkeleton ? undefined : { x: 3 }}
                  transition={{ duration: 0.2 }}
                >
                  <Link
                    href="/docs"
                    onClick={showSkeleton ? (e) => e.preventDefault() : undefined}
                    className={`inline-flex items-center gap-1.5 text-sm text-[rgb(var(--text-secondary))] hover:text-[rgb(var(--primary))] transition-colors ${
                      showSkeleton ? 'pointer-events-none' : ''
                    }`}
                  >
                    <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-4 shrink-0" />}>
                      {() => <ChevronLeft className="h-4 w-4" />}
                    </SkeletonSlot>
                    <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-16" />}>
                      {() => '返回文库'}
                    </SkeletonSlot>
                  </Link>
                </motion.div>
              </div>
              {sidebarContent}
            </motion.aside>

            {/* 右侧：文件阅读区 */}
            <motion.div
              ref={contentRef}
              className="h-full overflow-y-auto scrollbar-thin py-6 px-4 sm:px-8 lg:px-10 xl:px-14"
              onClick={handleContentClick}
              variants={contentVariants}
              initial={showSkeleton ? 'visible' : 'hidden'}
              animate="visible"
            >
              <article
                className={`${
                  isPdf || isHtmlDoc || readerPrefs.width === 'wide'
                    ? 'max-w-5xl'
                    : 'max-w-3xl'
                } mx-auto`}
              >
                <motion.header
                  className="mb-1 pb-2 border-b border-[rgb(var(--border))]"
                  variants={headerVariants}
                >
                  <h1 className="text-3xl sm:text-4xl font-bold text-[rgb(var(--text))] mb-3 leading-tight">
                    <SkeletonSlot fallback={<SkeletonBlock className="h-9 sm:h-10 w-2/3" />}>
                      {() => doc?.meta.filename.replace(/\.[^.]+$/, '')}
                    </SkeletonSlot>
                  </h1>
                  <div className="mb-3 flex flex-wrap items-center gap-x-3 gap-y-2 min-h-5 text-sm">
                    {isPdf && doc && (
                      <>
                        <span className="inline-flex items-center rounded-full bg-[rgb(var(--primary)/0.08)] px-2 py-0.5 text-xs font-semibold text-[rgb(var(--primary))]">
                          PDF
                        </span>
                        {pdfPageCount != null ? (
                          <label className="inline-flex items-center gap-1 text-xs text-[rgb(var(--text-muted))] tabular-nums">
                            第
                            <input
                              type="number"
                              min={1}
                              max={pdfPageCount}
                              value={pdfPageInput}
                              onChange={(e) => setPdfPageInput(e.target.value)}
                              onKeyDown={(e) => {
                                if (e.key === 'Enter') {
                                  jumpToPdfPage(Number(pdfPageInput))
                                  ;(e.target as HTMLInputElement).blur()
                                }
                              }}
                              onBlur={() => {
                                jumpToPdfPage(Number(pdfPageInput) || pdfCurrentPage)
                              }}
                              className="w-11 rounded-md border border-[rgb(var(--border))] bg-transparent px-1.5 py-0.5 text-center text-xs tabular-nums text-[rgb(var(--text))] outline-none focus:border-[rgb(var(--primary))]"
                              aria-label="跳转到页"
                            />
                            / {pdfPageCount} 页
                          </label>
                        ) : (
                          <span className="text-xs text-[rgb(var(--text-muted))]">加载中…</span>
                        )}
                      </>
                    )}
                    <SkeletonSlot
                      fallback={
                        <>
                          <SkeletonBlock className="h-4 w-4 shrink-0" />
                          <SkeletonBlock className="h-4 w-12" />
                        </>
                      }
                    >
                      {() => doc ? (
                        <BookmarkButton
                          type="DOC"
                          contentKey={currentMeta?.docId || currentMeta?.id || doc.meta.docId || doc.meta.id || null}
                          showLabel
                          iconClassName="h-4 w-4"
                          className="gap-1.5 font-medium"
                        />
                      ) : null}
                    </SkeletonSlot>
                    {isHtmlDoc && doc && (
                      <a
                        href={apiHtmlUrl}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="inline-flex items-center gap-1.5 text-sm font-medium text-[rgb(var(--text-secondary))] hover:text-[rgb(var(--primary))] transition-colors"
                        title="在新标签页直接打开该 HTML"
                      >
                        <ExternalLink className="h-4 w-4" />
                        新标签页打开
                      </a>
                    )}
                    <a
                      href={`${apiFileUrl}?download=1`}
                      className="inline-flex items-center gap-1.5 text-sm font-medium text-[rgb(var(--text-secondary))] hover:text-[rgb(var(--primary))] transition-colors"
                      title="下载原文件"
                    >
                      <Download className="h-4 w-4" />
                      下载
                    </a>
                    {!isPdf && !isHtmlDoc && doc && (
                      <div className="ml-auto flex items-center gap-2">
                        <span className="text-xs tabular-nums text-[rgb(var(--text-muted))]">
                          已读 {Math.round(readProgress)}%
                        </span>
                        <div className="relative">
                          <button
                            type="button"
                            onClick={() => setSettingsOpen((v) => !v)}
                            className="inline-flex h-7 items-center gap-1 rounded-md px-2 text-sm font-semibold text-[rgb(var(--text-secondary))] transition-colors hover:bg-[rgb(var(--hover))]"
                            title="阅读设置"
                            aria-label="阅读设置"
                            aria-expanded={settingsOpen}
                          >
                            Aa
                          </button>
                          {settingsOpen && (
                            <ReaderSettings
                              prefs={readerPrefs}
                              onChange={setReaderPrefs}
                              onClose={() => setSettingsOpen(false)}
                            />
                          )}
                        </div>
                      </div>
                    )}
                    {isPdf && doc && (
                      <div
                        className="ml-auto inline-flex items-center gap-0.5 text-[rgb(var(--text-secondary))]"
                        role="toolbar"
                        aria-label="PDF 阅读工具栏"
                      >
                        <button
                          type="button"
                          onClick={() =>
                            setPdfZoom((z) =>
                              Math.max(PDF_MIN_ZOOM, Math.round((z - PDF_ZOOM_STEP) * 10) / 10)
                            )
                          }
                          className="inline-flex h-7 w-7 items-center justify-center rounded-md text-[rgb(var(--text-secondary))] transition-colors hover:bg-[rgb(var(--hover))] disabled:opacity-35 disabled:hover:bg-transparent"
                          disabled={pdfZoom <= PDF_MIN_ZOOM}
                          title="缩小（Ctrl -）"
                          aria-label="缩小"
                        >
                          <Minus className="h-3.5 w-3.5" />
                        </button>
                        <button
                          type="button"
                          onClick={() => setPdfZoom(1)}
                          className="min-w-11 rounded-md px-1.5 py-1 text-center text-xs tabular-nums text-[rgb(var(--text-secondary))] transition-colors hover:bg-[rgb(var(--hover))]"
                          title="恢复 100%（Ctrl 0）"
                          aria-label="重置缩放"
                        >
                          {Math.round(pdfZoom * 100)}%
                        </button>
                        <button
                          type="button"
                          onClick={() =>
                            setPdfZoom((z) =>
                              Math.min(PDF_MAX_ZOOM, Math.round((z + PDF_ZOOM_STEP) * 10) / 10)
                            )
                          }
                          className="inline-flex h-7 w-7 items-center justify-center rounded-md text-[rgb(var(--text-secondary))] transition-colors hover:bg-[rgb(var(--hover))] disabled:opacity-35 disabled:hover:bg-transparent"
                          disabled={pdfZoom >= PDF_MAX_ZOOM}
                          title="放大（Ctrl +）"
                          aria-label="放大"
                        >
                          <Plus className="h-3.5 w-3.5" />
                        </button>
                        <span className="mx-1 h-3.5 w-px bg-[rgb(var(--border))]" aria-hidden="true" />
                        <button
                          type="button"
                          onClick={() => setPdfZoom(1)}
                          className="inline-flex h-7 w-7 items-center justify-center rounded-md text-[rgb(var(--text-secondary))] transition-colors hover:bg-[rgb(var(--hover))] disabled:opacity-35 disabled:hover:bg-transparent"
                          disabled={pdfZoom === 1}
                          title="适应宽度（Ctrl 0）"
                          aria-label="适应宽度"
                        >
                          <Maximize2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    )}
                  </div>
                </motion.header>

                <SkeletonSlot
                  fallback={
                    isPdf ? (
                      <div
                        className="w-full border border-[rgb(var(--border))] rounded-lg overflow-hidden"
                        style={{ height: 'calc(100dvh - 220px)' }}
                      >
                        <SkeletonBlock className="h-full w-full rounded-none" />
                      </div>
                    ) : (
                      <div className="space-y-6">
                        <div className="space-y-3">
                          <SkeletonBlock className="h-5 w-1/2" />
                          <SkeletonBlock className="h-4 w-full" />
                          <SkeletonBlock className="h-4 w-11/12" />
                          <SkeletonBlock className="h-4 w-4/5" />
                        </div>
                        <div className="space-y-3">
                          <SkeletonBlock className="h-5 w-2/5" />
                          <SkeletonBlock className="h-4 w-full" />
                          <SkeletonBlock className="h-4 w-full" />
                          <SkeletonBlock className="h-4 w-3/4" />
                        </div>
                        <SkeletonBlock className="h-32 w-full rounded-lg" />
                        <div className="space-y-3">
                          <SkeletonBlock className="h-4 w-full" />
                          <SkeletonBlock className="h-4 w-5/6" />
                          <SkeletonBlock className="h-4 w-2/3" />
                        </div>
                      </div>
                    )
                  }
                >
                  {() => {
                    if (!doc) return null
                    const docType = doc.meta.type.startsWith('.') ? doc.meta.type.slice(1) : doc.meta.type
                    if (docType === 'pdf') {
                      return (
                        <motion.div
                          initial={{ opacity: 0 }}
                          animate={{ opacity: 1 }}
                          transition={{ delay: 0.2 }}
                        >
                          <PdfReader
                            docId={fileDocId}
                            title={doc.meta.title}
                            zoom={pdfZoom}
                            onZoomChange={setPdfZoom}
                            onPageCountChange={setPdfPageCount}
                          />
                        </motion.div>
                      )
                    }
                    if (docType === 'html' || docType === 'htm') {
                      return (
                        <motion.iframe
                          src={apiHtmlUrl}
                          sandbox="allow-scripts allow-popups allow-popups-to-escape-sandbox"
                          className="w-full border border-[rgb(var(--border))] rounded-lg bg-white"
                          style={{ height: 'calc(100dvh - 220px)' }}
                          title={doc.meta.title}
                          initial={{ opacity: 0 }}
                          animate={{ opacity: 1 }}
                          transition={{ delay: 0.15 }}
                        />
                      )
                    }
                    if (sanitizedHtml) {
                      return (
                        <motion.div
                          className="doc-reader-surface"
                          data-reader-theme={
                            readerPrefs.theme === 'auto' ? undefined : readerPrefs.theme
                          }
                          initial={{ opacity: 0 }}
                          animate={{ opacity: 1 }}
                          transition={{ delay: 0.2, duration: 0.5 }}
                        >
                          <div
                            className="doc-read-prose doc-reader-prose"
                            style={
                              {
                                '--reader-font-size': `${readerPrefs.fontSize}px`,
                                '--reader-line-height': String(readerPrefs.lineHeight),
                              } as CSSProperties
                            }
                            dangerouslySetInnerHTML={{ __html: sanitizedHtml }}
                          />
                        </motion.div>
                      )
                    }
                    return (
                      <div className="text-center py-12 text-[rgb(var(--text-muted))]">
                        <p>暂无内容</p>
                      </div>
                    )
                  }}
                </SkeletonSlot>
              </article>
            </motion.div>
          </div>
        </main>
      </motion.div>
    </SkeletonScope>
  )
}
