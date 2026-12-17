'use client'

import Image from 'next/image'
import Link from 'next/link'
import { motion, AnimatePresence, type Variants } from 'framer-motion'
import { Star } from 'lucide-react'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'

export interface Project {
  id: number
  title: string
  content: string
  techs: string
  pic_url: string
  url: string
  type: number // 0: 不展示  1：完整项目, 2: 工具箱, 3: 小游戏 4：小练习
  recommend: boolean // 新增：是否推荐项目
}

export type ProjectLayout = 'large' | 'small'

interface ProjectCardSkeletonProps {
  skeleton: true
  layout: ProjectLayout
  project?: never
  searchQuery?: never
}

interface ProjectCardRealProps {
  skeleton?: false
  layout: ProjectLayout
  project: Project
  searchQuery: string
}

export type ProjectCardProps = ProjectCardSkeletonProps | ProjectCardRealProps

const CARD_CLASS =
  'project-card bg-[rgb(var(--card))] backdrop-blur-sm rounded-xl shadow-sm overflow-hidden border border-[rgb(var(--border))] group'

const containerVariants: Variants = {
  hidden: { opacity: 0 },
  visible: {
    opacity: 1,
    transition: {
      staggerChildren: 0.1,
      delayChildren: 0.2
    }
  }
}

const cardVariants: Variants = {
  hidden: { opacity: 0, y: 30, scale: 0.95 },
  visible: {
    opacity: 1,
    y: 0,
    scale: 1,
    transition: {
      duration: 0.5,
      ease: [0.25, 0.1, 0.25, 1]
    }
  },
  hover: {
    y: -4,
    transition: {
      duration: 0.3,
      ease: 'easeOut'
    }
  }
}

const tagVariants: Variants = {
  hidden: { opacity: 0, scale: 0.8 },
  visible: {
    opacity: 1,
    scale: 1,
    transition: {
      duration: 0.3
    }
  },
  hover: {
    scale: 1.05,
    transition: {
      duration: 0.15
    }
  }
}

const formatTechs = (techs: string) => techs.split(',').map(tech => tech.trim())

const highlightText = (text: string, query: string) => {
  if (!query) return <span>{text}</span>

  const lowerQuery = query.toLowerCase()
  const lowerText = text.toLowerCase()
  const index = lowerText.indexOf(lowerQuery)

  if (index === -1) return <span>{text}</span>

  const before = text.substring(0, index)
  const match = text.substring(index, index + query.length)
  const after = text.substring(index + query.length)

  return (
    <span>
      {before}
      <span className="bg-[rgb(var(--primary)/0.3)] text-[rgb(var(--primary))] px-0.5 rounded">
        {match}
      </span>
      {highlightText(after, query)}
    </span>
  )
}

export function ProjectCard(props: ProjectCardProps) {
  const skeleton = props.skeleton === true
  const real = skeleton ? null : props
  const isLarge = props.layout === 'large'

  const imageRegion = (
    <div className={isLarge ? 'relative h-40 md:h-48 overflow-hidden' : 'relative h-40 overflow-hidden'}>
      <SkeletonSlot fallback={<SkeletonBlock className="absolute inset-0 rounded-none" />}>
        {() => {
          if (!real) return null
          return (
            <motion.div
              className="w-full h-full"
              whileHover={{ scale: 1.05 }}
              transition={{ duration: 0.5 }}
            >
              <Image
                src={real.project.pic_url}
                alt={real.project.title}
                width={isLarge ? 600 : 400}
                height={320}
                loading="lazy"
                sizes={isLarge ? '(max-width: 640px) 100vw, (max-width: 1024px) 50vw, 600px' : undefined}
                className="object-cover w-full h-full"
              />
            </motion.div>
          )
        }}
      </SkeletonSlot>
      {/* 推荐标签 */}
      <SkeletonSlot fallback={null}>
        {() => {
          if (!real) return null
          return (
            <AnimatePresence>
              {real.project.recommend && (
                <motion.div
                  initial={{ opacity: 0, scale: 0.8, x: 20 }}
                  animate={{ opacity: 1, scale: 1, x: 0 }}
                  exit={{ opacity: 0, scale: 0.8 }}
                  transition={{ duration: 0.3, delay: 0.1 }}
                  className="absolute top-2 right-2 bg-[rgb(var(--primary))] text-white px-2.5 py-1 rounded-full flex items-center shadow-lg"
                >
                  <Star className="h-3 w-3 mr-1 fill-[#fbbf24] text-[#fbbf24]" />
                  <span className="text-xs font-bold tracking-wider">推荐</span>
                </motion.div>
              )}
            </AnimatePresence>
          )
        }}
      </SkeletonSlot>
    </div>
  )

  const contentRegion = (
    <div className={isLarge ? 'p-4 md:p-5' : 'p-3'}>
      <div className="flex items-start">
        <SkeletonSlot
          fallback={
            isLarge ? (
              <div className="mb-2 flex-1 space-y-2">
                <SkeletonBlock className="h-5 w-3/4" />
                <SkeletonBlock className="h-5 w-1/2" />
              </div>
            ) : (
              <div className="mb-1.5 flex-1">
                <SkeletonBlock className="h-5 w-3/4" />
              </div>
            )
          }
        >
          {() => {
            if (!real) return null
            return (
              <motion.h3
                className={
                  isLarge
                    ? 'text-lg font-bold mb-2 text-[rgb(var(--card-foreground))] group-hover:text-[rgb(var(--primary))] transition-colors line-clamp-2 flex-1'
                    : 'text-base font-semibold mb-1.5 text-[rgb(var(--card-foreground))] group-hover:text-[rgb(var(--primary))] transition-colors line-clamp-1 flex-1'
                }
                whileHover={{ x: isLarge ? 4 : 3 }}
                transition={{ duration: 0.2 }}
              >
                {highlightText(real.project.title, real.searchQuery)}
              </motion.h3>
            )
          }}
        </SkeletonSlot>
      </div>
      <SkeletonSlot
        fallback={
          <div className={isLarge ? 'mb-3 space-y-1.5' : 'mb-2.5 space-y-1.5'}>
            <SkeletonBlock className={isLarge ? 'h-4 w-full' : 'h-3 w-full'} />
            <SkeletonBlock className={isLarge ? 'h-4 w-2/3' : 'h-3 w-2/3'} />
          </div>
        }
      >
        {() => {
          if (!real) return null
          return (
            <p
              className={
                isLarge
                  ? 'text-[rgb(var(--muted-foreground))] text-sm mb-3 line-clamp-2'
                  : 'text-[rgb(var(--muted-foreground))] text-xs mb-2.5 line-clamp-2'
              }
            >
              {highlightText(real.project.content, real.searchQuery)}
            </p>
          )
        }}
      </SkeletonSlot>
      <SkeletonSlot
        fallback={
          <div className={isLarge ? 'flex flex-wrap gap-1.5' : 'flex flex-wrap gap-1'}>
            {(isLarge ? ['w-12', 'w-16', 'w-10'] : ['w-8', 'w-11']).map((width, index) => (
              <span
                key={index}
                className={`inline-flex rounded border border-[rgb(var(--border))] ${
                  isLarge ? 'px-2 py-1' : 'px-1.5 py-0.5'
                } text-xs`}
              >
                <SkeletonBlock className={`h-4 ${width}`} />
              </span>
            ))}
          </div>
        }
      >
        {() => {
          if (!real) return null
          const query = real.searchQuery
          return (
            <motion.div
              className={isLarge ? 'flex flex-wrap gap-1.5' : 'flex flex-wrap gap-1'}
              variants={containerVariants}
              initial="hidden"
              animate="visible"
            >
              {formatTechs(real.project.techs).map((tech, idx) => (
                <motion.span
                  key={idx}
                  variants={tagVariants}
                  whileHover="hover"
                  className={`bg-[rgb(var(--muted))] text-[rgb(var(--primary))] text-xs ${
                    isLarge ? 'px-2 py-1' : 'px-1.5 py-0.5'
                  } rounded border cursor-default ${
                    query && tech.toLowerCase().includes(query.toLowerCase())
                      ? 'border-[rgb(var(--primary))] bg-[rgb(var(--primary)/0.1)]'
                      : isLarge
                        ? 'border-[rgb(var(--border))] hover:bg-[rgb(var(--primary)/0.05)]'
                        : 'border-[rgb(var(--border))]'
                  } transition-colors`}
                >
                  {highlightText(tech, query)}
                </motion.span>
              ))}
            </motion.div>
          )
        }}
      </SkeletonSlot>
    </div>
  )

  const cardContent = isLarge ? (
    <div className="grid grid-cols-1 md:grid-cols-2">
      {imageRegion}
      {contentRegion}
    </div>
  ) : (
    <>
      {imageRegion}
      {contentRegion}
    </>
  )

  const linkClassName = isLarge ? 'block' : 'block h-full'

  if (!real) {
    return (
      <SkeletonScope active>
        <div className={CARD_CLASS}>
          <div className={linkClassName}>{cardContent}</div>
        </div>
      </SkeletonScope>
    )
  }

  return (
    <SkeletonScope active={false}>
      <motion.div
        variants={cardVariants}
        initial="hidden"
        animate="visible"
        whileHover="hover"
        className={`${CARD_CLASS} hover:shadow-lg hover:border-[rgb(var(--primary)/0.5)]`}
      >
        <Link
          href={real.project.url}
          target="_blank"
          rel={isLarge ? 'noopener noreferrer' : 'noopener'}
          className={linkClassName}
        >
          {cardContent}
        </Link>
      </motion.div>
    </SkeletonScope>
  )
}

export default ProjectCard
