'use client'

import { useRef } from 'react'
import Image from 'next/image'
import { User, Clock, Heart, MessageCircle, ArrowBigUpDash } from 'lucide-react'
import { FileGallery } from './FileGallery'
import { CommentList } from './CommentList'
import EmojiPicker from '@/components/shared/EmojiPicker'
import BookmarkButton from '@/components/BookmarkButton'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'
import type { Essay, UserInfo } from '../types'
import { formatDate } from '../utils'

interface EssayCardRealProps {
  skeleton?: false
  essay: Essay
  isMobile: boolean
  userInfo: UserInfo | null
  administrator: boolean
  commentInput: string
  replyInputs: Record<number, string>
  showReplyBox: Record<number, boolean>
  onToggleLike: (essayId: number) => void
  onSubmitComment: (essayId: number, content: string) => void
  onSubmitReply: (essayId: number, commentId: number) => void
  onDeleteComment: (essayId: number, commentId: number) => void
  onCommentChange: (essayId: number, value: string) => void
  onReplyChange: (commentId: number, value: string) => void
  onToggleReplyBox: (commentId: number, currentValue: boolean) => void
  openFile: (url: string) => void
}

interface EssayCardSkeletonProps {
  skeleton: true
  isMobile?: boolean
}

export type EssayCardProps = EssayCardRealProps | EssayCardSkeletonProps

export function EssayCard(props: EssayCardProps) {
  const skeleton = props.skeleton === true
  const real = skeleton ? null : props
  const isMobile = props.isMobile
  const commentInputRef = useRef<HTMLTextAreaElement>(null)

  const handleSubmitComment = () => {
    if (!real) return
    real.onSubmitComment(real.essay.id, real.commentInput)
    setTimeout(() => {
      if (commentInputRef.current) {
        commentInputRef.current.focus()
      }
    }, 0)
  }

  const outerClassName = skeleton
    ? 'w-full bg-[rgb(var(--bg)/0.85)] backdrop-blur-sm overflow-hidden'
    : isMobile
      ? 'w-full bg-[rgb(var(--bg)/0.85)] backdrop-blur-sm'
      : 'bg-[rgb(var(--bg)/0.85)] backdrop-blur-sm transition-all duration-300 hover:shadow-lg overflow-hidden'

  // 路由级骨架拿不到 isMobile，用响应式类与真实卡片的两档内边距保持一致
  const paddingClassName =
    isMobile === undefined ? 'px-4 py-2 md:px-6' : isMobile ? 'px-4 py-2' : 'px-6 py-2'
  const contentClassName = `mb-4 ${isMobile ? 'text-base' : ''} overflow-hidden`
  const interactionClassName = `flex justify-between items-center ${
    isMobile === undefined
      ? 'pt-1 pb-2 md:pt-2 md:pb-0 md:mb-2'
      : isMobile
        ? 'pt-1 pb-2'
        : 'pt-2 mb-2'
  }`

  return (
    <SkeletonScope active={skeleton}>
      <div className={outerClassName}>
        <div className={paddingClassName}>
          {/* 用户信息 */}
          <div className="flex items-center mb-4">
            <SkeletonSlot fallback={<SkeletonBlock className="w-10 h-10 rounded-full shrink-0" />}>
              {() => {
                if (!real) return null
                const { essay } = real
                return essay.avatar ? (
                  <div className="relative w-10 h-10 rounded-full overflow-hidden shrink-0">
                    <Image src={essay.avatar} alt={`${essay.nickname}的头像`} fill loading="eager" className="object-cover" />
                  </div>
                ) : (
                  <div className="w-10 h-10 rounded-full bg-[rgb(var(--muted))] flex items-center justify-center text-[rgb(var(--primary))] shrink-0">
                    <User className="h-5 w-5" />
                  </div>
                )
              }}
            </SkeletonSlot>

            <div className="ml-3 flex-1">
              <div className="flex flex-wrap items-center justify-between">
                <div className="flex items-center gap-2">
                  <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-20" />}>
                    {() => {
                      if (!real) return null
                      return (
                        <>
                          <span className="font-medium text-[rgb(var(--card-foreground))]">{real.essay.nickname}</span>
                          {real.essay.recommend && (
                            <div className="flex items-center text-[rgb(var(--primary))]">
                              <ArrowBigUpDash className="h-4 w-4 fill-[rgb(var(--primary))]" />
                            </div>
                          )}
                        </>
                      )
                    }}
                  </SkeletonSlot>
                </div>
                <SkeletonSlot fallback={<SkeletonBlock className="h-3.5 w-16 ml-2" />}>
                  {() => {
                    if (!real) return null
                    return (
                      <span className="text-[rgb(var(--muted-foreground))] text-sm flex items-center gap-1 ml-2">
                        <Clock className="h-3 w-3" />
                        {formatDate(real.essay.createTime)}
                      </span>
                    )
                  }}
                </SkeletonSlot>
              </div>
            </div>
          </div>

          {/* 内容区域：标题（可选）+ 正文 */}
          <div className={contentClassName}>
            <SkeletonSlot
              fallback={
                <>
                  <div className="text-xl font-semibold mb-3">
                    <SkeletonBlock className="h-6 w-3/5" />
                  </div>
                  <div className="text-[rgb(var(--muted-foreground))] leading-relaxed space-y-2">
                    <SkeletonBlock className="h-4 w-full" />
                    <SkeletonBlock className="h-4 w-full" />
                    <SkeletonBlock className="h-4 w-2/3" />
                  </div>
                </>
              }
            >
              {() => {
                if (!real) return null
                return (
                  <>
                    {real.essay.title && (
                      <h3 className="text-xl font-semibold text-[rgb(var(--card-foreground))] mb-3">{real.essay.title}</h3>
                    )}
                    {real.essay.content && (
                      <div className="text-[rgb(var(--muted-foreground))] leading-relaxed whitespace-pre-line">
                        {real.essay.content}
                      </div>
                    )}
                  </>
                )
              }}
            </SkeletonSlot>
          </div>

          {/* 文件展示区域：骨架不预设媒体高度，避免凭空拉高卡片 */}
          <SkeletonSlot fallback={null}>
            {() => {
              if (!real) return null
              return <FileGallery essay={real.essay} isMobile={real.isMobile} openFile={real.openFile} />
            }}
          </SkeletonSlot>

          {/* 互动区域 */}
          <div className={interactionClassName}>
            <div className="flex items-center gap-1">
              <SkeletonSlot
                fallback={
                  <>
                    <SkeletonBlock className="h-8 w-14 rounded-full" />
                    <SkeletonBlock className="h-8 w-10 rounded-full" />
                  </>
                }
              >
                {() => {
                  if (!real) return null
                  const { essay, userInfo } = real
                  return (
                    <>
                      <button
                        onClick={() => real.onToggleLike(essay.id)}
                        disabled={!userInfo}
                        className={`flex items-center gap-1.5 px-3 py-1.5 rounded-full text-sm transition-all ${
                          !userInfo
                            ? 'text-[rgb(var(--muted-foreground)/0.6)] cursor-not-allowed'
                            : essay.isLiked
                              ? 'bg-red-50 hover:bg-red-100'
                              : 'text-[rgb(var(--muted-foreground))] hover:bg-[rgb(var(--muted)/0.8)] hover:text-[rgb(var(--muted-foreground)/0.8)]'
                        }`}
                        style={essay.isLiked && userInfo ? { color: '#ef4444' } : undefined}
                      >
                        {essay.isLiked ? (
                          <Heart className="h-4 w-4" style={{ fill: '#ef4444', color: '#ef4444' }} />
                        ) : (
                          <Heart className="h-4 w-4" />
                        )}
                        <span>{essay.likeCount}</span>
                      </button>

                      <BookmarkButton
                        type="ESSAY"
                        contentKey={essay.id}
                        iconClassName="h-4 w-4"
                        className="gap-1.5 px-3 py-1.5 rounded-full text-sm hover:bg-[rgb(var(--muted)/0.8)]"
                      />
                    </>
                  )
                }}
              </SkeletonSlot>
            </div>

            <SkeletonSlot fallback={<SkeletonBlock className="h-8 w-14 rounded-full shrink-0" />}>
              {() => {
                if (!real) return null
                return (
                  <button className="flex items-center gap-1.5 px-3 py-1.5 rounded-full text-sm text-[rgb(var(--muted-foreground))] hover:bg-[rgb(var(--muted)/0.8)] hover:text-[rgb(var(--muted-foreground)/0.8)] transition-all">
                    <MessageCircle className="h-4 w-4" />
                    <span>{real.essay.commentCount}</span>
                  </button>
                )
              }}
            </SkeletonSlot>
          </div>

          {/* 评论输入框 */}
          <div className="flex items-center gap-2 mb-2">
            <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-5 shrink-0 rounded-full" />}>
              {() => <EmojiPicker getTextarea={() => commentInputRef.current} buttonClassName="shrink-0" />}
            </SkeletonSlot>
            <SkeletonSlot fallback={<SkeletonBlock className="flex-1 h-9 rounded-full" />}>
              {() => {
                if (!real) return null
                return (
                  <textarea
                    ref={commentInputRef}
                    value={real.commentInput}
                    onChange={e => real.onCommentChange(real.essay.id, e.target.value)}
                    placeholder="写下你的评论..."
                    className="flex-1 bg-[rgb(var(--muted))] border border-[rgb(var(--border)/0.6)] rounded-full px-4 py-2 text-sm text-[rgb(var(--card-foreground))] placeholder-[rgb(var(--muted-foreground))/0.6] focus:outline-none focus:ring-1 focus:ring-[rgb(var(--primary)/0.4)] focus:border-[rgb(var(--primary)/0.6)] transition-colors resize-none h-9"
                  />
                )
              }}
            </SkeletonSlot>
            <SkeletonSlot fallback={<SkeletonBlock className="shrink-0 h-8 w-14 rounded-full" />}>
              {() => {
                if (!real) return null
                return (
                  <button
                    onClick={handleSubmitComment}
                    disabled={!real.commentInput?.trim() || !real.userInfo}
                    className={`shrink-0 px-4 py-1.5 rounded-full text-sm font-medium transition-colors ${
                      real.commentInput?.trim() && real.userInfo
                        ? 'bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary)/0.9)] text-white'
                        : 'bg-[rgb(var(--muted))] text-[rgb(var(--muted-foreground)/0.5)] cursor-not-allowed'
                    }`}
                  >
                    发布
                  </button>
                )
              }}
            </SkeletonSlot>
          </div>

          {/* 评论列表 */}
          <SkeletonSlot
            fallback={
              <div className="px-3 py-1.5">
                <div className="flex items-center gap-2">
                  <SkeletonBlock className="h-4 w-12 shrink-0" />
                  <SkeletonBlock className="h-4 flex-1" />
                </div>
              </div>
            }
          >
            {() => {
              if (!real) return null
              return (
                <CommentList
                  essay={real.essay}
                  isMobile={real.isMobile}
                  userInfo={real.userInfo}
                  administrator={real.administrator}
                  replyInputs={real.replyInputs}
                  showReplyBox={real.showReplyBox}
                  onDeleteComment={real.onDeleteComment}
                  onToggleReplyBox={real.onToggleReplyBox}
                  onReplyChange={real.onReplyChange}
                  onSubmitReply={real.onSubmitReply}
                />
              )
            }}
          </SkeletonSlot>
        </div>
      </div>
    </SkeletonScope>
  )
}

export default EssayCard
