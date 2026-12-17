import { notFound } from 'next/navigation'
import SkeletonLab from './SkeletonLab'

// 必须动态求值：静态预渲染时 notFound() 会生成 200 状态的 404 页面
export const dynamic = 'force-dynamic'

export default function SkeletonLabPage() {
  if (process.env.NODE_ENV === 'production') notFound()
  return <SkeletonLab />
}
