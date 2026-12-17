'use client'

import { useState } from 'react'
import Image from 'next/image'
import Link from 'next/link'
import { motion, type Variants } from 'framer-motion'
import { ExternalLink, Star, Sparkles } from 'lucide-react'
import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

interface Project {
  id: number
  title: string
  content: string
  techs: string
  pic_url: string
  url: string
  type: number
  recommend: boolean
}

interface PlayClientProps {
  initialProjects: Project[]
}

const containerVariants: Variants = {
  hidden: { opacity: 0 },
  visible: {
    opacity: 1,
    transition: { staggerChildren: 0.1, delayChildren: 0.2 }
  }
}

const cardVariants: Variants = {
  hidden: { opacity: 0, y: 25, scale: 0.96 },
  visible: {
    opacity: 1,
    y: 0,
    scale: 1,
    transition: { duration: 0.5, ease: [0.25, 0.1, 0.25, 1] }
  }
}

const GRID_CLASS = 'grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6'

// 卡片底色柔和新变色（供不支持背景渐变卡片时作为左边缘强调色）
const CARD_ACCENTS = [
  'rgba(192,132,252,0.6)',  // purple
  'rgba(244,114,182,0.6)',  // pink
  'rgba(251,146,60,0.6)',   // orange
  'rgba(96,165,250,0.6)',   // blue
  'rgba(74,222,128,0.6)',   // green
  'rgba(252,211,77,0.6)',   // yellow
]

type PlayCardProps =
  | { skeleton: true; project?: never; index: number }
  | { skeleton?: false; project: Project; index: number }

function PlayCard(props: PlayCardProps) {
  const { index } = props
  const skeleton = props.skeleton === true
  const project = props.skeleton === true ? null : props.project
  const [imgError, setImgError] = useState(false)
  const accent = CARD_ACCENTS[index % CARD_ACCENTS.length]

  return (
    <SkeletonScope active={skeleton}>
      <motion.div
        variants={skeleton ? undefined : cardVariants}
        initial={skeleton ? false : undefined}
        className="group h-full"
      >
        <div
          className="relative bg-[rgb(var(--card))] rounded-2xl overflow-hidden border border-[rgb(var(--border))] transition-all duration-500 hover:-translate-y-1.5 h-full flex flex-col"
          style={{
            boxShadow: `0 4px 20px -8px ${accent.replace('0.6', '0.15')}`
          }}
        >
          {/* 顶部彩条 */}
          <SkeletonSlot fallback={<SkeletonBlock className="h-1 w-full rounded-none" />}>
            {() => (
              <div
                className="h-1 w-full"
                style={{ background: `linear-gradient(90deg, transparent, ${accent}, transparent)` }}
              />
            )}
          </SkeletonSlot>

          {/* 图片区 */}
          <div className="relative h-44 overflow-hidden">
            <SkeletonSlot fallback={<SkeletonBlock className="absolute inset-0 rounded-none" />}>
              {() => (
                <>
                  {project!.pic_url && !imgError ? (
                    <Image
                      src={project!.pic_url}
                      alt={project!.title}
                      fill
                      className="object-cover transition-transform duration-700 group-hover:scale-110"
                      onError={() => setImgError(true)}
                      sizes="(max-width: 640px) 100vw, (max-width: 1024px) 50vw, 33vw"
                    />
                  ) : (
                    <div
                      className="w-full h-full flex items-center justify-center"
                      style={{ background: `linear-gradient(135deg, ${accent.replace('0.6', '0.1')}, transparent 60%)` }}
                    >
                      <Sparkles className="h-10 w-10" style={{ color: accent, opacity: 0.6 }} />
                    </div>
                  )}

                  {/* 渐变遮罩 */}
                  <div
                    className="absolute inset-0 opacity-0 group-hover:opacity-100 transition-opacity duration-500 flex items-center justify-center"
                    style={{ background: `linear-gradient(180deg, transparent 40%, ${accent.replace('0.6', '0.5')})` }}
                  >
                    <ExternalLink className="h-7 w-7 text-white/90 drop-shadow-lg" />
                  </div>

                  {/* 推荐标签 */}
                  {project!.recommend && (
                    <div className="absolute top-3 left-3 z-10 flex items-center gap-1 bg-black/40 backdrop-blur-md px-2.5 py-1 rounded-full">
                      <Star className="h-3 w-3 fill-yellow-400 text-yellow-400" />
                      <span className="text-[11px] text-white font-medium">推荐</span>
                    </div>
                  )}
                </>
              )}
            </SkeletonSlot>
          </div>

          {/* 信息区 */}
          <div className="p-5 flex flex-col flex-1">
            <SkeletonSlot
              fallback={
                <div className="mb-2 flex h-6 items-center">
                  <SkeletonBlock className="h-4 w-2/3" />
                </div>
              }
            >
              {() => (
                <h3
                  className="text-base font-bold mb-2 line-clamp-1 text-[rgb(var(--card-foreground))] group-hover:text-[rgb(var(--primary))] transition-colors"
                >
                  {project!.title}
                </h3>
              )}
            </SkeletonSlot>

            <SkeletonSlot
              fallback={
                <div className="text-sm leading-relaxed mb-4" style={{ minHeight: '2.6em' }}>
                  <div className="flex h-5 items-center">
                    <SkeletonBlock className="h-3.5 w-full" />
                  </div>
                  <div className="flex h-5 items-center">
                    <SkeletonBlock className="h-3.5 w-2/3" />
                  </div>
                </div>
              }
            >
              {() => (
                <p
                  className="text-sm text-[rgb(var(--muted-foreground))] mb-4 line-clamp-2 leading-relaxed"
                  style={{ minHeight: '2.6em' }}
                >
                  {project!.content || ' '}
                </p>
              )}
            </SkeletonSlot>

            {/* 技术栈标签 */}
            <div className="flex flex-wrap gap-1.5 mb-4" style={{ minHeight: '1.75rem' }}>
              <SkeletonSlot
                fallback={
                  <>
                    <SkeletonBlock className="h-[22px] w-14 rounded-full" />
                    <SkeletonBlock className="h-[22px] w-16 rounded-full" />
                  </>
                }
              >
                {() => (
                  <>
                    {project!.techs && project!.techs.split(',').slice(0, 3).map((tech, i) => (
                      <span
                        key={i}
                        className="text-[11px] px-2 py-0.5 rounded-full border font-medium transition-colors"
                        style={{
                          borderColor: CARD_ACCENTS[i % CARD_ACCENTS.length].replace('0.6', '0.3'),
                          color: CARD_ACCENTS[i % CARD_ACCENTS.length].replace('0.6', '0.9'),
                          background: CARD_ACCENTS[i % CARD_ACCENTS.length].replace('0.6', '0.08')
                        }}
                      >
                        {tech.trim()}
                      </span>
                    ))}
                  </>
                )}
              </SkeletonSlot>
            </div>

            <SkeletonSlot
              fallback={
                <div className="mt-auto flex items-center gap-1.5 h-5">
                  <SkeletonBlock className="h-3.5 w-14" />
                  <SkeletonBlock className="h-3.5 w-3.5" />
                </div>
              }
            >
              {() => (
                <Link
                  href={project!.url}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="inline-flex items-center gap-1.5 text-sm font-medium transition-all duration-300 group-hover:gap-2 mt-auto"
                  style={{ color: accent.replace('0.6', '1') }}
                >
                  探索项目
                  <span className="inline-block transition-transform group-hover:translate-x-0.5">→</span>
                </Link>
              )}
            </SkeletonSlot>
          </div>
        </div>
      </motion.div>
    </SkeletonScope>
  )
}

function EmptyState() {
  return (
    <motion.div
      initial={{ opacity: 0, scale: 0.9 }}
      animate={{ opacity: 1, scale: 1 }}
      className="text-center py-16"
    >
      <Sparkles className="h-16 w-16 mx-auto mb-4 text-[rgb(var(--muted-foreground))]" style={{ opacity: 0.3 }} />
      <h3 className="text-xl font-bold mb-2 text-[rgb(var(--foreground))]">暂无创意项目</h3>
      <p className="text-sm text-[rgb(var(--muted-foreground))]">一些小练习正在创作中，敬请期待~</p>
    </motion.div>
  )
}

export default function PlayClient({ initialProjects }: PlayClientProps) {
  const forceSkeleton = useSkeletonPreview()

  const projects = initialProjects || []

  return (
    <div className="min-h-screen relative overflow-hidden">
      {/* 氛围光球 */}
      <div
        className="absolute top-0 left-0 w-[500px] h-[500px] rounded-full blur-[130px] pointer-events-none"
        style={{ background: 'rgba(192,132,252,0.05)', transform: 'translate(-30%, -20%)' }}
      />
      <div
        className="absolute bottom-0 right-0 w-[450px] h-[450px] rounded-full blur-[120px] pointer-events-none"
        style={{ background: 'rgba(244,114,182,0.05)', transform: 'translate(20%, 20%)' }}
      />
      <div
        className="absolute top-1/2 left-1/2 w-[350px] h-[350px] rounded-full blur-[100px] pointer-events-none"
        style={{ background: 'rgba(251,146,60,0.04)', transform: 'translate(-50%, -50%)' }}
      />

      <div className="relative z-10 max-w-7xl mx-auto px-4 py-8">
        {/* 标题区 */}
        <motion.div
          className="text-center mb-12"
          initial={forceSkeleton ? false : { opacity: 0, y: -20 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.6 }}
        >
          <h1
            className="text-4xl sm:text-6xl font-light mb-4 tracking-tight"
            style={{
              fontFamily: "'Poiret One', 'Noto Serif SC Variable', serif",
              background: 'linear-gradient(135deg, #c084fc 0%, #f472b6 50%, #fb923c 100%)',
              WebkitBackgroundClip: 'text',
              WebkitTextFillColor: 'transparent',
              lineHeight: 1.2
            }}
          >
            创意实验室
          </h1>
          <p className="text-sm text-[rgb(var(--muted-foreground))] max-w-md mx-auto leading-relaxed">
            一些有趣的网页小练习，探索创意与交互的可能性
          </p>
        </motion.div>

        {/* 内容区 */}
        {forceSkeleton ? (
          <SkeletonGroup className={GRID_CLASS} label="正在加载创意项目">
            {[0, 1, 2].map(i => (
              <PlayCard key={i} skeleton index={i} />
            ))}
          </SkeletonGroup>
        ) : projects.length === 0 ? (
          <EmptyState />
        ) : (
          <motion.div
            className={GRID_CLASS}
            variants={containerVariants}
            initial="hidden"
            animate="visible"
          >
            {projects.map((project, index) => (
              <PlayCard key={project.id} project={project} index={index} />
            ))}
          </motion.div>
        )}

        {/* 底部 */}
        <motion.div
          className="text-center mt-16 pb-8"
          initial={forceSkeleton ? false : { opacity: 0 }}
          animate={{ opacity: 1 }}
          transition={{ delay: 0.8 }}
        >
          <p className="text-xs text-[rgb(var(--muted-foreground))]" style={{ opacity: 0.5 }}>
            ✦ 用好奇心打造 ✦
          </p>
        </motion.div>
      </div>
    </div>
  )
}
