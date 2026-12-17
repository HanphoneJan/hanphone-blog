'use client'

import { useState, useEffect, useCallback, useMemo, useRef, forwardRef } from 'react'
import Image from 'next/image'
import { motion, AnimatePresence, type Variants } from 'framer-motion'
import { useUser } from '@/contexts/UserContext'
import { ASSETS } from '@/lib/constants'
import { Send, Delete, Sparkles } from 'lucide-react'
import { useMessages, type Message } from './hooks/useMessages'
import BgOverlay from '@/app/(main)/components/BgOverlay'
import { ConfirmDialog } from '@/components/shared/ConfirmDialog'
import EmojiPicker from '@/components/shared/EmojiPicker'
import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import {
  RefreshingContent,
  SkeletonScope,
  SkeletonSlot,
  resolveLoadingState
} from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'
import './message.css'

// ============================================
// 右侧滚动导航条组件
// ============================================
interface ScrollNavBarProps {
  messages: Message[]
  activeId: number | null
  onNavigate: (id: number) => void
  isVisible: boolean
}

const ScrollNavBar = ({ messages, activeId, onNavigate, isVisible }: ScrollNavBarProps) => {
  const [hoveredIndex, setHoveredIndex] = useState<number | null>(null)
  
  if (!isVisible || messages.length === 0) return null

  const handleClick = (messageId: number, index: number) => {
    onNavigate(messageId)
    const element = document.getElementById(messageId.toString())
    if (element) {
      const headerHeight = document.querySelector('.site-header')?.clientHeight || 56
      window.scrollTo({ top: element.offsetTop - headerHeight - 16, behavior: 'smooth' })
    }
  }

  return (
    <div className="fixed right-4 top-1/2 -translate-y-1/2 z-50 hidden md:flex flex-col items-center">
      {/* 细长的轨道 */}
      <div className="relative flex flex-col items-center py-2">
        {/* 背景线 */}
        <div 
          className="absolute w-px bg-[rgb(var(--msg-border))] rounded-full"
          style={{ 
            top: '12px', 
            bottom: '12px',
            opacity: 0.5 
          }} 
        />
        
        {/* 指示点 */}
        <div className="relative flex flex-col gap-1.5">
          {messages.map((message, index) => {
            const isActive = activeId === message.id
            const isHovered = hoveredIndex === index
            
            return (
              <button
                key={message.id}
                onClick={() => handleClick(message.id, index)}
                onMouseEnter={() => setHoveredIndex(index)}
                onMouseLeave={() => setHoveredIndex(null)}
                className="relative w-6 h-5 flex items-center justify-center group"
                title={`${message.nickname} 的留言`}
              >
                {/* 点 */}
                <span 
                  className={`
                    block rounded-full transition-all duration-200
                    ${isActive 
                      ? 'w-2 h-2 bg-[rgb(var(--msg-accent))]' 
                      : isHovered
                        ? 'w-1.5 h-1.5 bg-[rgb(var(--msg-text))]'
                        : 'w-1 h-1 bg-[rgb(var(--msg-muted))]'
                    }
                  `}
                  style={{
                    opacity: isActive ? 1 : isHovered ? 0.8 : 0.5
                  }}
                />
                
                {/* 悬停提示 */}
                <AnimatePresence>
                  {isHovered && (
                    <motion.div
                      initial={{ opacity: 0, x: 5 }}
                      animate={{ opacity: 1, x: 0 }}
                      exit={{ opacity: 0, x: 5 }}
                      className="absolute right-7 top-1/2 -translate-y-1/2 whitespace-nowrap"
                    >
                      <div className="bg-[rgb(var(--msg-surface))] border border-[rgb(var(--msg-border))] rounded px-2 py-1 text-xs text-[rgb(var(--msg-text))] shadow-lg">
                        {message.nickname}
                      </div>
                    </motion.div>
                  )}
                </AnimatePresence>
              </button>
            )
          })}
        </div>
      </div>
    </div>
  )
}

// 留言项入场动画
const messageItemVariants: Variants = {
  initial: { opacity: 0, y: 10 },
  animate: { 
    opacity: 1, 
    y: 0,
    transition: { duration: 0.3 }
  },
  exit: { 
    opacity: 0,
    transition: { duration: 0.2 }
  }
}

// 列表容器交错动画
const listContainerVariants: Variants = {
  initial: {},
  animate: {
    transition: {
      staggerChildren: 0.04
    }
  }
}

// ============================================
// 子组件
// ============================================

/** 头像组件 */
const MsgAvatar = ({ 
  src, 
  alt,
  size = 'md'
}: { 
  src: string
  alt: string
  size?: 'sm' | 'md' | 'lg'
}) => {
  const sizeClasses = {
    sm: 'w-8 h-8',
    md: 'w-10 h-10',
    lg: 'w-11 h-11'
  }

  return (
    <div className={`msg-avatar ${sizeClasses[size]} shrink-0`}>
      <SkeletonSlot fallback={<SkeletonBlock className="msg-skeleton h-full w-full" />}>
        {() => (
          <Image
            src={src || ASSETS.DEFAULT_AVATAR}
            alt={alt}
            fill
            loading="eager"
            className="object-cover"
          />
        )}
      </SkeletonSlot>
    </div>
  )
}

/** 按钮组件 */
interface MsgButtonProps {
  children: React.ReactNode
  onClick?: () => void
  disabled?: boolean
  variant?: 'primary' | 'secondary'
  icon?: React.ReactNode
  type?: 'button' | 'submit'
}

const MsgButton = ({ 
  children, 
  onClick, 
  disabled = false,
  variant = 'primary',
  icon,
  type = 'button'
}: MsgButtonProps) => {
  const baseClasses = variant === 'primary' ? 'msg-btn' : 'msg-btn msg-btn-secondary'

  return (
    <button
      type={type}
      onClick={onClick}
      disabled={disabled}
      className={`${baseClasses} ${disabled ? 'opacity-50 cursor-not-allowed' : ''}`}
    >
      {icon && <span>{icon}</span>}
      {children}
    </button>
  )
}

/** 文本域组件 */
interface MsgTextareaProps {
  value: string
  onChange: (e: React.ChangeEvent<HTMLTextAreaElement>) => void
  placeholder?: string
  rows?: number
  maxLength?: number
}

const MsgTextarea = forwardRef<HTMLTextAreaElement, MsgTextareaProps>(({
  value,
  onChange,
  placeholder = '',
  rows = 2,
  maxLength = 500
}, ref) => (
  <div className="relative">
    <textarea
      ref={ref}
      value={value}
      onChange={onChange}
      rows={rows}
      placeholder={placeholder}
      maxLength={maxLength}
      className="msg-textarea py-2 px-1"
    />
    <div className="absolute bottom-1 right-1 text-xs msg-meta opacity-60">
      {value.length}/{maxLength}
    </div>
  </div>
))
MsgTextarea.displayName = 'MsgTextarea'


/** 空状态组件 */
const EmptyState = () => (
  <div className="msg-empty">
    <div className="msg-empty-icon">📝</div>
    <p className="msg-empty-text">还没有留言，快来抢沙发吧～</p>
  </div>
)

/** 黑板角落装饰 */
const MsgCorner = ({ position }: { position: 'tl' | 'tr' | 'bl' | 'br' }) => {
  const positionClasses = {
    tl: 'top-4 left-4',
    tr: 'top-4 right-4',
    bl: 'bottom-4 left-4',
    br: 'bottom-4 right-4'
  }

  return (
    <div className={`msg-corner ${positionClasses[position]}`}>
      <svg viewBox="0 0 40 40">
        {position === 'tl' && (
          <path d="M5 20 Q 10 5, 20 5 M5 35 Q 15 25, 20 15" />
        )}
        {position === 'tr' && (
          <path d="M35 20 Q 30 5, 20 5 M35 35 Q 25 25, 20 15" />
        )}
        {position === 'bl' && (
          <path d="M5 20 Q 10 35, 20 35 M5 5 Q 15 15, 20 25" />
        )}
        {position === 'br' && (
          <path d="M35 20 Q 30 35, 20 35 M35 5 Q 25 15, 20 25" />
        )}
      </svg>
    </div>
  )
}

// ============================================
// 留言项（真实渲染 + 骨架态同构）
// ============================================

interface MessageItemUi {
  administrator: boolean
  isMobile: boolean
  collapsedReplies: Set<number>
  replyingMessageId: number | null
  replyForm: Record<number, string>
  isSubmitting: boolean
  replyTextareaRefs: React.MutableRefObject<Map<number, HTMLTextAreaElement>>
  formatDateTime: (dateString: string) => string
  onToggleReply: (messageId: number) => void
  onToggleCollapse: (rootId: number) => void
  onDeleteMessage: (id: number) => void
  onReplyChange: (e: React.ChangeEvent<HTMLTextAreaElement>, messageId: number) => void
  onReply: (messageId: number) => void
  onCancelReply: () => void
}

interface MessageItemProps {
  message?: Message
  level?: number
  rootId?: number
  skeleton?: boolean
  skeletonBadge?: boolean
  skeletonReplies?: boolean
  ui: MessageItemUi
}

function MessageItem({
  message,
  level = 0,
  rootId,
  skeleton = false,
  skeletonBadge = false,
  skeletonReplies = false,
  ui
}: MessageItemProps) {
  const isRootMessage = level === 0

  return (
    <SkeletonScope active={skeleton}>
      <motion.li
        id={skeleton ? undefined : message!.id.toString()}
        className={`${isRootMessage ? 'msg-root scroll-mt-24' : 'msg-reply msg-reply-indent'}`}
        variants={skeleton ? undefined : messageItemVariants}
        initial={skeleton ? false : 'initial'}
        animate={skeleton ? undefined : 'animate'}
        exit={skeleton ? undefined : 'exit'}
      >
        <div className="flex gap-3">
          {/* 头像 */}
          <MsgAvatar
            src={skeleton ? '' : message!.avatar}
            alt={skeleton ? '' : message!.nickname}
            size={isRootMessage ? 'md' : 'sm'}
          />

          {/* 内容区 */}
          <div className="flex-1 min-w-0">
            {/* 头部信息 - 昵称、UP标识、回复对象在同一行 */}
            <div className="flex items-center gap-2 flex-wrap">
              <SkeletonSlot
                fallback={
                  <>
                    <SkeletonBlock
                      className={`msg-skeleton ${isRootMessage ? 'h-4 w-20' : 'h-3.5 w-16'}`}
                    />
                    {skeletonBadge && (
                      <SkeletonBlock className="msg-skeleton h-4 w-10" />
                    )}
                  </>
                }
              >
                {() => (
                  <>
                    <span className="msg-nickname">
                      {message!.nickname}
                      {message!.parentMessage && (
                        <span className="text-[rgb(var(--msg-muted))]"> 回复 <span className="text-[rgb(var(--msg-accent))]">@{message!.parentMessage.nickname}</span></span>
                      )}
                    </span>
                    {message!.adminMessage && (
                      <span className="msg-up-badge">
                        <Sparkles className="w-3 h-3" />
                        UP
                      </span>
                    )}
                  </>
                )}
              </SkeletonSlot>
            </div>

            {/* 留言内容 */}
            <SkeletonSlot
              fallback={
                <div className="msg-content mt-1">
                  <SkeletonBlock className="msg-skeleton h-4 w-full" />
                  <SkeletonBlock className="msg-skeleton mt-2 h-4 w-2/3" />
                </div>
              }
            >
              {() => (
                <p
                  className="msg-content mt-1"
                  onClick={() => ui.isMobile && ui.onToggleReply(message!.id)}
                >
                  {message!.content}
                </p>
              )}
            </SkeletonSlot>

            {/* 操作栏 - B站风格紧凑排列 */}
            <div className="flex items-center gap-2 mt-2">
              <SkeletonSlot
                fallback={
                  <>
                    <SkeletonBlock
                      className={`msg-skeleton ${isRootMessage ? 'h-3 w-14' : 'h-3 w-12'}`}
                    />
                    {!ui.isMobile && (
                      <SkeletonBlock className="msg-skeleton h-3.5 w-9" />
                    )}
                    {ui.administrator && (
                      <SkeletonBlock className="msg-skeleton h-3.5 w-12" />
                    )}
                  </>
                }
              >
                {() => {
                  const isReplying = ui.replyingMessageId === message!.id
                  return (
                    <>
                      <span className="msg-meta">{ui.formatDateTime(message!.createTime)}</span>

                      {!ui.isMobile && (
                        <button
                          onClick={() => ui.onToggleReply(message!.id)}
                          className="msg-action"
                        >
                          {isReplying ? '取消' : '回复'}
                        </button>
                      )}

                      {ui.administrator && (
                        <button
                          onClick={() => ui.onDeleteMessage(message!.id)}
                          className="msg-action hover:text-red-400"
                        >
                          <Delete className="w-3 h-3 inline mr-0.5" />
                          删除
                        </button>
                      )}
                    </>
                  )
                }}
              </SkeletonSlot>
            </div>

            {/* 回复输入框 */}
            <SkeletonSlot fallback={null}>
              {() => {
                const isReplying = ui.replyingMessageId === message!.id
                if (!isReplying) return null
                return (
                  <div className="msg-reply-box">
                    <MsgTextarea
                      ref={(el) => {
                        if (el) ui.replyTextareaRefs.current.set(message!.id, el)
                        else ui.replyTextareaRefs.current.delete(message!.id)
                      }}
                      value={ui.replyForm[message!.id] || ''}
                      onChange={(e) => ui.onReplyChange(e, message!.id)}
                      rows={2}
                      placeholder={`回复 @${message!.nickname}...`}
                    />
                    <div className="flex justify-between items-center mt-2">
                      <EmojiPicker getTextarea={() => ui.replyTextareaRefs.current.get(message!.id) || null} />
                      <div className="flex gap-2">
                        <MsgButton
                          variant="secondary"
                          onClick={ui.onCancelReply}
                        >
                          取消
                        </MsgButton>
                        <MsgButton
                          onClick={() => ui.onReply(message!.id)}
                          disabled={ui.isSubmitting || !ui.replyForm[message!.id]?.trim()}
                          icon={<Send className="w-3.5 h-3.5" />}
                        >
                          {ui.isSubmitting ? '发送中...' : '发送'}
                        </MsgButton>
                      </div>
                    </div>
                  </div>
                )
              }}
            </SkeletonSlot>

            {/* 子回复列表 */}
            <SkeletonSlot
              fallback={
                skeletonReplies ? (
                  <div className="mt-0">
                    <div className="msg-expand-btn pointer-events-none">
                      <SkeletonBlock className="msg-skeleton h-3 w-14" />
                    </div>
                    <ul className="mt-0 space-y-1">
                      <MessageItem
                        skeleton
                        level={level + 1}
                        skeletonReplies={false}
                        ui={ui}
                      />
                    </ul>
                  </div>
                ) : null
              }
            >
              {() => {
                const hasChildren = message!.children && message!.children.length > 0
                if (!hasChildren) return null
                const collapseKey = rootId || message!.id
                const isCollapsed = ui.collapsedReplies.has(collapseKey)
                return (
                  <div className="mt-0">
                    <button
                      onClick={() => ui.onToggleCollapse(collapseKey)}
                      className="msg-expand-btn"
                    >
                      <span style={{ transform: isCollapsed ? 'rotate(0deg)' : 'rotate(90deg)', display: 'inline-block', transition: 'transform 0.2s' }}>
                        ▶
                      </span>
                      <span>{message!.children!.length} 条回复</span>
                    </button>

                    {!isCollapsed && (
                      <ul className="mt-0 space-y-1">
                        {message!.children!.map(child => (
                          <MessageItem
                            key={child.id}
                            message={child}
                            level={level + 1}
                            rootId={rootId || message!.id}
                            ui={ui}
                          />
                        ))}
                      </ul>
                    )}
                  </div>
                )
              }}
            </SkeletonSlot>
          </div>
        </div>
      </motion.li>
    </SkeletonScope>
  )
}

// ============================================
// 主组件
// ============================================

export default function MessageClient() {
  const { userInfo, administrator } = useUser()
  const { messages, loading, publish, reply, remove } = useMessages(userInfo, administrator)
  const forceSkeleton = useSkeletonPreview()
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData: messages.length > 0,
    forceSkeleton
  })

  // 表单状态
  const [messageForm, setMessageForm] = useState({ content: '' })
  const [replyForm, setReplyForm] = useState<Record<number, string>>({})
  const [replyingMessageId, setReplyingMessageId] = useState<number | null>(null)
  
  // UI 状态
  const [screenWidth, setScreenWidth] = useState(1200)
  const [collapsedReplies, setCollapsedReplies] = useState<Set<number>>(new Set())
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [confirmDialog, setConfirmDialog] = useState<{ isOpen: boolean; messageId: number | null }>({
    isOpen: false,
    messageId: null,
  })

  // 哈希路由状态
  const [visibleMessageId, setVisibleMessageId] = useState<number | null>(null)
  const hasScrolledToHash = useRef(false)
  const visibleObserverRef = useRef<IntersectionObserver | null>(null)

  // textarea refs for emoji picker
  const messageTextareaRef = useRef<HTMLTextAreaElement>(null)
  const replyTextareaRefs = useRef<Map<number, HTMLTextAreaElement>>(new Map())

  // 响应式检测
  useEffect(() => {
    const handleResize = () => setScreenWidth(window.innerWidth)
    handleResize()
    window.addEventListener('resize', handleResize)
    return () => window.removeEventListener('resize', handleResize)
  }, [])

  const isMobile = useMemo(() => screenWidth < 768, [screenWidth])

  // 处理哈希跳转 - 只在初始加载时执行一次
  useEffect(() => {
    if (typeof window !== 'undefined' && messages.length > 0 && !hasScrolledToHash.current) {
      const hash = window.location.hash
      if (hash) {
        const messageId = parseInt(hash.slice(1))
        if (!isNaN(messageId)) {
          const element = document.getElementById(messageId.toString())
          if (element) {
            hasScrolledToHash.current = true
            setTimeout(() => {
              const headerHeight = document.querySelector('.site-header')?.clientHeight || 56
              window.scrollTo({ top: element.offsetTop - headerHeight - 16, behavior: 'smooth' })
            }, 100)
          }
        }
      }
    }
  }, [messages])

  // 可见性观察器 - 选择最靠近视口顶部的可见留言
  useEffect(() => {
    if (visibleObserverRef.current) {
      visibleObserverRef.current.disconnect()
    }

    visibleObserverRef.current = new IntersectionObserver(
      entries => {
        // 找到所有可见的元素，选择最靠近视口顶部的
        const visibleEntries = entries.filter(entry => entry.isIntersecting)
        
        if (visibleEntries.length > 0) {
          // 按距离视口顶部的距离排序，选择最靠近顶部的
          const topMostEntry = visibleEntries.reduce((top, current) => {
            return current.boundingClientRect.top < top.boundingClientRect.top ? current : top
          })
          const messageId = parseInt(topMostEntry.target.id)
          if (!isNaN(messageId)) {
            setVisibleMessageId(messageId)
          }
        }
      },
      { rootMargin: '-80px 0px -50% 0px', threshold: 0 }
    )

    if (typeof window !== 'undefined') {
      // 只观察根留言，不观察回复
      messages.forEach(message => {
        const element = document.getElementById(message.id.toString())
        if (element) {
          visibleObserverRef.current?.observe(element)
        }
      })
    }

    return () => {
      if (visibleObserverRef.current) {
        visibleObserverRef.current.disconnect()
      }
    }
  }, [messages])

  // 更新URL哈希 - 只有用户主动滚动导致 visibleMessageId 变化时才更新
  useEffect(() => {
    if (typeof window !== 'undefined' && messages.length > 0) {
      // 只有用户滚动导致 visibleMessageId 变化时才更新 URL，不设置默认值
      if (visibleMessageId !== null) {
        window.history.replaceState({}, '', `#${visibleMessageId}`)
      }
    }
  }, [visibleMessageId, messages])

  // 处理输入变化
  const handleInputChange = useCallback((e: React.ChangeEvent<HTMLTextAreaElement>) => {
    setMessageForm({ content: e.target.value })
  }, [])

  const handleReplyChange = useCallback((e: React.ChangeEvent<HTMLTextAreaElement>, messageId: number) => {
    setReplyForm(prev => ({ ...prev, [messageId]: e.target.value }))
  }, [])

  // 发布留言
  const handlePublish = useCallback(async () => {
    if (!messageForm.content.trim()) return
    
    setIsSubmitting(true)
    try {
      const ok = await publish(messageForm.content)
      if (ok) setMessageForm({ content: '' })
    } finally {
      setIsSubmitting(false)
    }
  }, [messageForm.content, publish])

  // 回复留言
  const handleReply = useCallback(async (messageId: number) => {
    const replyContent = replyForm[messageId] || ''
    if (!replyContent.trim()) return

    setIsSubmitting(true)
    try {
      const ok = await reply(messageId, replyContent)
      if (ok) {
        setReplyForm(prev => {
          const newReplies = { ...prev }
          delete newReplies[messageId]
          return newReplies
        })
        setReplyingMessageId(null)
      }
    } finally {
      setIsSubmitting(false)
    }
  }, [replyForm, reply])

  // 删除留言 - 打开确认弹窗
  const handleDeleteMessage = useCallback(async (id: number) => {
    setConfirmDialog({ isOpen: true, messageId: id })
  }, [])

  // 确认删除
  const handleConfirmDelete = useCallback(async () => {
    const id = confirmDialog.messageId
    if (id === null) return
    setConfirmDialog({ isOpen: false, messageId: null })
    await remove(id)
    if (replyingMessageId === id) setReplyingMessageId(null)
  }, [confirmDialog.messageId, remove, replyingMessageId])

  // 取消删除
  const handleCancelDelete = useCallback(() => {
    setConfirmDialog({ isOpen: false, messageId: null })
  }, [])

  // 切换回复框
  const toggleReply = useCallback((messageId: number) => {
    setReplyingMessageId(prev => prev === messageId ? null : messageId)
  }, [])

  // 切换回复折叠
  const toggleCollapse = useCallback((rootId: number) => {
    setCollapsedReplies(prev => {
      const next = new Set(prev)
      if (next.has(rootId)) next.delete(rootId)
      else next.add(rootId)
      return next
    })
  }, [])

  // 格式化时间
  const formatDateTime = useCallback((dateString: string): string => {
    const date = new Date(dateString)
    const now = new Date()
    const diffMs = now.getTime() - date.getTime()
    const diffMinutes = Math.floor(diffMs / (1000 * 60))
    const diffHours = Math.floor(diffMs / (1000 * 60 * 60))
    const diffDays = Math.floor(diffMs / (1000 * 60 * 60 * 24))

    if (diffMinutes < 60) {
      return diffMinutes <= 1 ? '刚刚' : `${diffMinutes}分钟前`
    } else if (diffHours < 24) {
      return `${diffHours}小时前`
    } else if (diffDays < 7) {
      return `${diffDays}天前`
    } else {
      return `${date.getMonth() + 1}-${date.getDate()}`
    }
  }, [])

  // 留言项共享状态与回调
  const itemUi: MessageItemUi = {
    administrator,
    isMobile,
    collapsedReplies,
    replyingMessageId,
    replyForm,
    isSubmitting,
    replyTextareaRefs,
    formatDateTime,
    onToggleReply: toggleReply,
    onToggleCollapse: toggleCollapse,
    onDeleteMessage: handleDeleteMessage,
    onReplyChange: handleReplyChange,
    onReply: handleReply,
    onCancelReply: () => setReplyingMessageId(null)
  }

  return (
    <div className="min-h-screen msg-container relative">
      <BgOverlay />
      
      {/* 右侧滚动导航条 - 桌面端 */}
      <ScrollNavBar 
        messages={messages}
        activeId={visibleMessageId}
        onNavigate={(id) => setVisibleMessageId(id)}
        isVisible={!isMobile && messages.length > 0}
      />
      
      <ConfirmDialog
        isOpen={confirmDialog.isOpen}
        title="删除留言"
        message="确定要删除这条留言吗？此操作不可恢复。"
        confirmText="删除"
        cancelText="取消"
        variant="danger"
        onConfirm={handleConfirmDelete}
        onCancel={handleCancelDelete}
      />
      {/* 黑板角落装饰 - 仅暗色主题显示 */}
      <MsgCorner position="tl" />
      <MsgCorner position="tr" />
      <MsgCorner position="bl" />
      <MsgCorner position="br" />

      <main className={`w-full max-w-3xl mx-auto relative z-10 ${isMobile ? 'px-3' : 'px-6'} py-4`}>
        {/* 标题 */}
        <motion.div 
          className="text-center mb-5"
          initial={forceSkeleton ? false : { opacity: 0, y: -10 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.4 }}
        >
          <h1 
            className="text-2xl md:text-3xl font-bold text-[rgb(var(--msg-text))] msg-title-line" 
            style={{ fontFamily: 'var(--msg-font-decorative)' }}
          >
            📝 留言板
          </h1>
          <p className="msg-meta text-sm mt-2 opacity-80">
            写下你的想法，和大家交流
          </p>
        </motion.div>

        {/* 输入区域 */}
        <motion.div 
          className="msg-input-area p-3 mb-2"
          initial={forceSkeleton ? false : { opacity: 0, y: 15 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.4, delay: 0.1 }}
        >
          <div className="flex gap-2">
            {!isMobile && (
              <MsgAvatar
                src={userInfo?.avatar || ''}
                alt={userInfo?.nickname || '访客'}
                size="lg"
              />
            )}
            <div className="flex-1">
              <MsgTextarea
                ref={messageTextareaRef}
                value={messageForm.content}
                onChange={handleInputChange}
                rows={isMobile ? 2 : 2}
                placeholder="在这里写下你的留言..."
              />
            </div>
          </div>

          {/* 操作栏：emoji 按钮 + 发布按钮 */}
          <div className="flex gap-2 items-center mt-1">
            {!isMobile ? (
              <div className="w-11 flex justify-center shrink-0">
                <EmojiPicker getTextarea={() => messageTextareaRef.current} />
              </div>
            ) : (
              <EmojiPicker getTextarea={() => messageTextareaRef.current} />
            )}
            <div className="flex-1 flex justify-end">
              <MsgButton
                onClick={handlePublish}
                disabled={isSubmitting || !messageForm.content.trim()}
                icon={<Send className="w-4 h-4" />}
              >
                {isSubmitting ? '发送中...' : '发布'}
              </MsgButton>
            </div>
          </div>
        </motion.div>

        {/* 留言列表 */}
        <motion.div 
          className="bg-[rgb(var(--msg-surface))] dark:bg-[rgb(var(--msg-surface)/0.3)] border border-[rgb(var(--msg-border))] dark:border-[rgb(var(--msg-border)/0.5)] rounded-lg px-3 py-1"
          initial={forceSkeleton ? false : { opacity: 0, y: 15 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.4, delay: 0.15 }}
        >
          {/* 列表头部 */}
          <div className="msg-header flex items-center justify-between">
            <h2 className="text-base font-semibold text-[rgb(var(--msg-text))]" style={{ fontFamily: 'var(--msg-font)' }}>
              💬 留言列表
            </h2>
            <span className="msg-meta text-xs">
              共 {messages.length} 条
            </span>
          </div>

          {/* 加载状态 */}
          {showSkeleton ? (
            <SkeletonGroup label="正在加载留言">
              <ul>
                <MessageItem skeleton skeletonBadge skeletonReplies ui={itemUi} />
                <MessageItem skeleton ui={itemUi} />
              </ul>
            </SkeletonGroup>
          ) : messages.length > 0 ? (
            <RefreshingContent refreshing={isRefreshing}>
              <motion.ul
                variants={listContainerVariants}
                initial="initial"
                animate="animate"
              >
                {messages.map(message => (
                  <MessageItem key={message.id} message={message} ui={itemUi} />
                ))}
              </motion.ul>
            </RefreshingContent>
          ) : (
            <EmptyState />
          )}
        </motion.div>
      </main>

    </div>
  )
}
