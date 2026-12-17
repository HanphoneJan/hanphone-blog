import { SkeletonGroup } from '@/components/shared/Skeleton'
import { EssaySkeleton } from './components/EssaySkeleton'

/** 与 EssayClient 同宽同布局的路由级骨架 */
export default function EssaysLoading() {
  return (
    <div className="min-h-screen z-1 flex flex-col bg-[rgb(var(--bg)/0.8)] overflow-hidden">
      <main className="flex-1 w-full mx-auto lg:py-0 relative z-10 px-0 md:px-6 lg:px-8">
        <div className="max-w-5xl mx-auto">
          <SkeletonGroup label="正在加载随笔" className="space-y-0">
            {[1, 2, 3].map(item => (
              <EssaySkeleton key={item} />
            ))}
          </SkeletonGroup>
        </div>
      </main>
    </div>
  )
}
