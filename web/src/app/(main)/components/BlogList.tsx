/**
 * 博客列表组件 - 杂志风卡片列表
 */

import { motion } from 'framer-motion'
import { BlogCard } from './BlogCard'
import { staggerContainerVariants } from '@/components/shared/PageTransition'
import { SkeletonGroup } from '@/components/shared/Skeleton'
import { RefreshingContent, resolveLoadingState } from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'
import type { Blog } from '../types'

interface BlogListProps {
  blogs: Blog[]
  loading: boolean
  visible: boolean
  pageSize: number
}

export function BlogList({ blogs, loading, visible, pageSize }: BlogListProps) {
  const forceSkeleton = useSkeletonPreview()
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData: blogs.length > 0,
    forceSkeleton
  })

  return (
    <div className="space-y-4">
      {showSkeleton ? (
        <SkeletonGroup label="博客列表加载中" className="space-y-4">
          {Array.from({ length: pageSize }).map((_, index) => (
            <BlogCard key={`blog-skeleton-${index}`} skeleton />
          ))}
        </SkeletonGroup>
      ) : (
        <RefreshingContent refreshing={isRefreshing}>
          <motion.div
            key='content'
            className={`space-y-4 transition-opacity duration-500 ${
              isRefreshing || visible ? 'opacity-100' : 'opacity-0'
            }`}
            variants={staggerContainerVariants}
            initial='initial'
            animate='animate'
            layout
          >
            {blogs.map((blog, index) => (
              <BlogCard key={blog.id} blog={blog} index={index} />
            ))}
          </motion.div>
        </RefreshingContent>
      )}
    </div>
  )
}
