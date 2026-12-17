/**
 * 博客卡片组件 - 杂志风横向卡片
 */

'use client'

import Image from 'next/image'
import Link from 'next/link'
import { Eye, Star, ChevronRight } from 'lucide-react'
import { motion } from 'framer-motion'
import { ROUTES, ASSETS } from '@/lib/constants'
import { formatDate } from '../utils'
import type { Blog } from '../types'
import { cardVariants } from '@/components/shared/PageTransition'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'

interface BlogCardBaseProps {
  index?: number
}

type BlogCardProps =
  | ({ skeleton: true; blog?: never } & BlogCardBaseProps)
  | ({ skeleton?: false; blog: Blog } & BlogCardBaseProps)

const CARD_CLASS =
  'blog-card group block bg-[rgb(var(--card))] rounded-xl border overflow-hidden cursor-pointer transition-all duration-300 hover:shadow-md'

export function BlogCard(props: BlogCardProps) {
  const isSkeleton = props.skeleton === true
  const index = props.index ?? 0
  const realBlog: Blog | null = props.skeleton === true ? null : props.blog

  const cardContent = (
    <div className="flex flex-col sm:flex-row">
      {/* 图片区 */}
      <div className="sm:w-[240px] flex-shrink-0">
        <div className="img-zoom-container relative h-[180px] sm:h-full w-full">
          <SkeletonSlot fallback={<SkeletonBlock className="absolute inset-0 rounded-none" />}>
            {() => (
              <Image
                src={realBlog!.firstPicture || realBlog!.type?.pic_url || ASSETS.DEFAULT_AVATAR}
                alt={realBlog!.title}
                fill
                sizes="(max-width: 640px) 100vw, 240px"
                loading="lazy"
                className="img-bg object-cover"
              />
            )}
          </SkeletonSlot>
          {/* 推荐标记 */}
          <SkeletonSlot fallback={null}>
            {() =>
              realBlog!.recommend ? (
                <div
                  className="absolute top-3 left-3 z-10 flex items-center gap-1 px-2 py-0.5 rounded-full text-xs font-medium"
                  style={{ background: 'rgba(250,204,21,0.9)', color: '#92400e' }}
                >
                  <Star className="w-3 h-3 fill-current" />
                  推荐
                </div>
              ) : null
            }
          </SkeletonSlot>
        </div>
      </div>

      {/* 内容区 */}
      <div className="flex-1 p-5 flex flex-col">
        <div className="flex items-center gap-2 mb-2">
          <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-14 rounded-md" />}>
            {() => (
              <span
                className="text-xs px-2 py-0.5 rounded-md font-medium"
                style={{ background: 'rgb(var(--color-7) / 0.1)', color: 'rgb(var(--color-7))' }}
              >
                {realBlog!.type.name}
              </span>
            )}
          </SkeletonSlot>
          <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-16" />}>
            {() => (
              <span className="text-xs" style={{ color: 'rgb(var(--text-muted))' }}>
                {/* 模拟阅读时间 */}
                {Math.max(3, Math.ceil(realBlog!.description.length / 150))} 分钟阅读
              </span>
            )}
          </SkeletonSlot>
        </div>

        <h3
          className="text-lg font-bold mb-2 transition-colors group-hover:text-[rgb(var(--primary))]"
          style={{ color: 'rgb(var(--text))' }}
        >
          <SkeletonSlot fallback={<SkeletonBlock className="h-7 w-3/4" />}>
            {() => realBlog!.title}
          </SkeletonSlot>
        </h3>

        <SkeletonSlot
          fallback={
            <div className="mb-4 flex-grow space-y-2">
              <SkeletonBlock className="h-4 w-full" />
              <SkeletonBlock className="h-4 w-5/6" />
            </div>
          }
        >
          {() => (
            <p className="text-sm line-clamp-2 mb-4 flex-grow" style={{ color: 'rgb(var(--text-muted))' }}>
              {realBlog!.description}
            </p>
          )}
        </SkeletonSlot>

        <div
          className="flex items-center justify-between pt-3"
          style={{ borderTop: '1px solid rgb(var(--border))' }}
        >
          <div className="flex items-center gap-3">
            <div className="w-6 h-6 rounded-full overflow-hidden relative">
              <SkeletonSlot fallback={<SkeletonBlock className="h-full w-full rounded-full" />}>
                {() => (
                  <Image
                    src={realBlog!.user.avatar || ASSETS.DEFAULT_AVATAR}
                    alt={realBlog!.user.nickname}
                    fill
                    className="object-cover"
                  />
                )}
              </SkeletonSlot>
            </div>
            <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-16" />}>
              {() => (
                <span className="text-sm font-medium" style={{ color: 'rgb(var(--text))' }}>
                  {realBlog!.user.nickname}
                </span>
              )}
            </SkeletonSlot>
            <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-20 hidden sm:block" />}>
              {() => (
                <span className="text-xs hidden sm:inline" style={{ color: 'rgb(var(--text-muted))' }}>
                  {formatDate(realBlog!.createTime)}
                </span>
              )}
            </SkeletonSlot>
          </div>

          <div className="flex items-center gap-3 text-xs" style={{ color: 'rgb(var(--text-muted))' }}>
            <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-10" />}>
              {() => (
                <span className="flex items-center gap-1">
                  <Eye className="w-3.5 h-3.5" />
                  {realBlog!.views}
                </span>
              )}
            </SkeletonSlot>
            <SkeletonSlot fallback={<SkeletonBlock className="h-4 w-10" />}>
              {() => (
                <span className="flex items-center gap-1 read-more-arrow" style={{ color: 'rgb(var(--primary))' }}>
                  阅读
                  <ChevronRight className="w-3.5 h-3.5" />
                </span>
              )}
            </SkeletonSlot>
          </div>
        </div>
      </div>
    </div>
  )

  return (
    <SkeletonScope active={isSkeleton}>
      <motion.div
        variants={isSkeleton ? undefined : cardVariants}
        initial={isSkeleton ? false : 'initial'}
        animate={isSkeleton ? undefined : 'animate'}
        exit={isSkeleton ? undefined : 'exit'}
        layout
        style={{ zIndex: index }}
      >
        {props.skeleton === true ? (
          <div className={CARD_CLASS} style={{ borderColor: 'rgb(var(--border))' }}>
            {cardContent}
          </div>
        ) : (
          <Link
            href={ROUTES.BLOG_DETAIL(props.blog.id)}
            className={CARD_CLASS}
            style={{ borderColor: 'rgb(var(--border))' }}
          >
            {cardContent}
          </Link>
        )}
      </motion.div>
    </SkeletonScope>
  )
}
