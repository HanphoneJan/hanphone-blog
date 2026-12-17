'use client'

import Image from 'next/image'
import Link from 'next/link'
import { motion } from 'framer-motion'
import { Calendar, Eye } from 'lucide-react'
import { ROUTES, ASSETS } from '@/lib/constants'
import type { Blog } from '../types'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'

interface ArticleRowBaseProps {
  index?: number
}

type ArticleRowProps =
  | ({ skeleton: true; blog?: never } & ArticleRowBaseProps)
  | ({ skeleton?: false; blog: Blog } & ArticleRowBaseProps)

export function ArticleRow(props: ArticleRowProps) {
  const isSkeleton = props.skeleton === true
  const index = props.index ?? 0
  const realBlog: Blog | null = props.skeleton === true ? null : props.blog

  const formatDate = (dateString: string) => {
    const date = new Date(dateString)
    return new Intl.DateTimeFormat('zh-CN', {
      year: 'numeric',
      month: 'short',
      day: 'numeric'
    }).format(date)
  }

  // 移动端简化日期显示
  const formatDateMobile = (dateString: string) => {
    const date = new Date(dateString)
    return `${date.getMonth() + 1}/${date.getDate()}`
  }

  const rowContent = (
    <div className="flex gap-4 p-4 rounded-xl border border-transparent hover:border-[rgb(var(--border))] hover:bg-[rgb(var(--card))] transition-all duration-300">
      {/* 缩略图 - 移动端适当放大 */}
      <div className="relative w-40 h-28 sm:w-52 sm:h-32 md:w-64 md:h-40 flex-shrink-0 rounded-lg overflow-hidden bg-[rgb(var(--muted))]">
        <SkeletonSlot fallback={<SkeletonBlock className="absolute inset-0 rounded-none" />}>
          {() =>
            realBlog!.firstPicture || realBlog!.type?.pic_url ? (
              <Image
                src={realBlog!.firstPicture || realBlog!.type?.pic_url}
                alt={realBlog!.title}
                fill
                className="object-cover transition-transform duration-300 group-hover:scale-105"
                sizes="(max-width: 640px) 160px, (max-width: 768px) 208px, 256px"
              />
            ) : (
              <div className="w-full h-full bg-gradient-to-br from-[rgb(var(--primary)/0.8)] to-[rgb(var(--primary-hover)/0.8)] flex items-center justify-center">
                <span className="text-white text-2xl font-bold">
                  {realBlog!.title.charAt(0)}
                </span>
              </div>
            )
          }
        </SkeletonSlot>
      </div>

      {/* 内容区域 */}
      <div className="flex-1 min-w-0 flex flex-col justify-between py-0.5">
        <div>
          <h3 className="text-base sm:text-lg font-medium text-[rgb(var(--text))] line-clamp-1 mb-2 group-hover:text-[rgb(var(--primary))] transition-colors">
            <SkeletonSlot fallback={<SkeletonBlock className="h-6 sm:h-7 w-3/4" />}>
              {() => realBlog!.title}
            </SkeletonSlot>
          </h3>
          <SkeletonSlot
            fallback={
              <div className="hidden sm:block space-y-2">
                <SkeletonBlock className="h-4 w-full" />
                <SkeletonBlock className="h-4 w-5/6" />
              </div>
            }
          >
            {() => (
              <p className="text-sm text-[rgb(var(--text-muted))] line-clamp-2 hidden sm:block">
                {realBlog!.description}
              </p>
            )}
          </SkeletonSlot>
        </div>

        {/* 元信息 - 移动端优化布局 */}
        <div className="flex flex-col sm:flex-row sm:items-center gap-2 sm:gap-3 text-xs text-[rgb(var(--text-muted))]">
          {/* 第一行：作者、日期、阅读量 */}
          <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
            {/* 作者头像和名字 */}
            <div className="flex items-center gap-1.5">
              <div className="relative w-4 h-4 rounded-full overflow-hidden border border-[rgb(var(--border))]">
                <SkeletonSlot fallback={<SkeletonBlock className="h-full w-full rounded-full" />}>
                  {() => (
                    <Image
                      src={realBlog!.user.avatar || ASSETS.DEFAULT_AVATAR}
                      alt={realBlog!.user.nickname}
                      fill
                      className="object-cover"
                      sizes="16px"
                    />
                  )}
                </SkeletonSlot>
              </div>
              <SkeletonSlot fallback={<SkeletonBlock className="h-3.5 w-14 sm:w-16" />}>
                {() => (
                  <span className="truncate max-w-[60px] sm:max-w-[80px]">{realBlog!.user.nickname}</span>
                )}
              </SkeletonSlot>
            </div>

            {/* 分隔符 - 桌面端显示 */}
            <span className="hidden sm:inline text-[rgb(var(--border))]">|</span>

            {/* 日期 */}
            <span className="flex items-center gap-1">
              <SkeletonSlot fallback={<SkeletonBlock className="w-3 h-3 rounded-sm" />}>
                {() => <Calendar className="w-3 h-3" />}
              </SkeletonSlot>
              <SkeletonSlot
                fallback={
                  <>
                    <SkeletonBlock className="hidden sm:block h-3.5 w-20" />
                    <SkeletonBlock className="sm:hidden h-3.5 w-8" />
                  </>
                }
              >
                {() => (
                  <>
                    <span className="hidden sm:inline">{formatDate(realBlog!.createTime)}</span>
                    <span className="sm:hidden">{formatDateMobile(realBlog!.createTime)}</span>
                  </>
                )}
              </SkeletonSlot>
            </span>

            {/* 阅读量 */}
            <span className="flex items-center gap-1">
              <SkeletonSlot fallback={<SkeletonBlock className="w-3 h-3 rounded-sm" />}>
                {() => <Eye className="w-3 h-3" />}
              </SkeletonSlot>
              <SkeletonSlot fallback={<SkeletonBlock className="h-3.5 w-8" />}>
                {() => realBlog!.views}
              </SkeletonSlot>
            </span>
          </div>

          {/* 第二行：分类标签（移动端）/ 右侧（桌面端） */}
          <SkeletonSlot fallback={<SkeletonBlock className="sm:ml-auto h-5 w-14 rounded" />}>
            {() => (
              <span className="sm:ml-auto px-2 py-0.5 bg-[rgb(var(--primary)/0.1)] text-[rgb(var(--primary))] rounded text-xs w-fit">
                {realBlog!.type.name}
              </span>
            )}
          </SkeletonSlot>
        </div>
      </div>
    </div>
  )

  return (
    <SkeletonScope active={isSkeleton}>
      <motion.article
        initial={isSkeleton ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.3, delay: isSkeleton ? 0 : index * 0.05 }}
        className="blog-card group"
      >
        {props.skeleton === true ? (
          <div className="block">{rowContent}</div>
        ) : (
          <Link href={ROUTES.BLOG_DETAIL(props.blog.id)} className="block">
            {rowContent}
          </Link>
        )}
      </motion.article>
    </SkeletonScope>
  )
}
