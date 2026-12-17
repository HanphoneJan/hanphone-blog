/**
 * 博客列表组件 - 杂志风卡片列表
 */

import { motion } from 'framer-motion'
import { BlogCard } from './BlogCard'
import { BlogListSkeleton } from './BlogSkeleton'
import { staggerContainerVariants } from '@/components/shared/PageTransition'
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
  const showSkeleton = forceSkeleton || loading

  return (
    <div className="space-y-4">
      {showSkeleton ? (
        <BlogListSkeleton count={pageSize} />
      ) : (
        <motion.div
          key='content'
          className={`space-y-4 transition-opacity duration-500 ${
            visible ? 'opacity-100' : 'opacity-0'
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
      )}
    </div>
  )
}
