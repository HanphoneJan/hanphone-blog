'use client'

import { useState, type ReactNode } from 'react'
import { ArticleRow } from '@/app/(main)/blog/components/ArticleRow'
import { BlogCard } from '@/app/(main)/components/BlogCard'
import { EssayCard } from '@/app/(main)/essays/components/EssayCard'
import { ProjectCard } from '@/app/(main)/projects/components/ProjectCard'
import type { Blog as HomeBlog } from '@/app/(main)/types'
import type { Blog as BlogListBlog } from '@/app/(main)/blog/types'
import type { Essay } from '@/app/(main)/essays/types'

const WIDTHS = [375, 768, 1280] as const

const blogListBlog: BlogListBlog = {
  id: 1,
  title: '用骨架屏同组件双态保持布局稳定',
  description: '骨架与真实内容共用同一个组件结构，页面改版后不再需要同步维护两份布局。',
  firstPicture: '/placeholder.png',
  createTime: '2026-12-18T00:00:00',
  views: 123,
  recommend: false,
  type: { id: 1, name: '技术', pic_url: '/placeholder.png' },
  user: { avatar: '/default-avatar.png', nickname: '寒枫' }
}

const homeBlog: HomeBlog = {
  ...blogListBlog,
  published: true
}

const essay: Essay = {
  id: 1,
  userId: 1,
  nickname: '寒枫',
  avatar: '/default-avatar.png',
  title: '记录一次骨架屏重构',
  content: '骨架屏和真实内容应该来自同一份组件结构，这样改版时只需要维护一处布局。',
  createTime: '2026-12-18T00:00:00',
  likeCount: 12,
  isLiked: false,
  comments: [],
  commentCount: 0,
  recommend: false
}

const project = {
  id: 1,
  title: '骨架实验室',
  content: '用于并排展示真实内容与骨架态，配合 Playwright 做结构尺寸回归。',
  techs: 'Next.js,TypeScript,Tailwind',
  pic_url: '/placeholder.png',
  url: '#',
  type: 2,
  recommend: false
}

const noop = () => {}

export default function SkeletonLab() {
  const [width, setWidth] = useState<number>(1280)
  const isMobile = width < 768

  return (
    <div className="min-h-screen bg-[rgb(var(--bg))] text-[rgb(var(--text))] p-4">
      <div className="mb-4 flex flex-wrap items-center gap-2">
        <h1 className="text-lg font-semibold">骨架实验室（仅开发环境）</h1>
        <div className="flex gap-1">
          {WIDTHS.map(item => (
            <button
              key={item}
              type="button"
              data-width={item}
              onClick={() => setWidth(item)}
              className={`rounded-md border px-2 py-1 text-xs ${
                width === item
                  ? 'border-[rgb(var(--primary))] bg-[rgb(var(--primary))] text-white'
                  : 'border-[rgb(var(--border))]'
              }`}
            >
              {item}px
            </button>
          ))}
        </div>
      </div>

      <div className="mx-auto space-y-6" style={{ width, maxWidth: '100%' }}>
        <LabPair id="articleRow" label="ArticleRow">
          <ArticleRow skeleton />
          <ArticleRow blog={blogListBlog} />
        </LabPair>

        <LabPair id="blogCard" label="BlogCard（首页）">
          <BlogCard skeleton />
          <BlogCard blog={homeBlog} />
        </LabPair>

        <LabPair id="essayCard" label="EssayCard">
          <EssayCard skeleton isMobile={isMobile} />
          <EssayCard
            essay={essay}
            isMobile={isMobile}
            userInfo={null}
            administrator={false}
            commentInput=""
            replyInputs={{}}
            showReplyBox={{}}
            onToggleLike={noop}
            onSubmitComment={noop}
            onSubmitReply={noop}
            onDeleteComment={noop}
            onCommentChange={noop}
            onReplyChange={noop}
            onToggleReplyBox={noop}
            openFile={noop}
          />
        </LabPair>

        <LabPair id="projectCardLarge" label="ProjectCard 大卡片">
          <ProjectCard skeleton layout="large" />
          <ProjectCard layout="large" project={project} searchQuery="" />
        </LabPair>

        <LabPair id="projectCardSmall" label="ProjectCard 小卡片">
          <ProjectCard skeleton layout="small" />
          <ProjectCard layout="small" project={project} searchQuery="" />
        </LabPair>
      </div>
    </div>
  )
}

function LabPair({
  id,
  label,
  children
}: {
  id: string
  label: string
  children: [ReactNode, ReactNode]
}) {
  return (
    <section data-testid={`lab-${id}`}>
      <h2 className="mb-2 text-sm font-medium text-[rgb(var(--muted-foreground))]">
        {label}：左骨架 / 右真实
      </h2>
      <div className="grid grid-cols-2 gap-4">
        <div data-testid={`skeleton-${id}`}>{children[0]}</div>
        <div data-testid={`content-${id}`}>{children[1]}</div>
      </div>
    </section>
  )
}
