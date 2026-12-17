import BgOverlay from '@/app/(main)/components/BgOverlay'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import { ProjectSkeleton } from './components/ProjectSkeleton'

/** 与 ProjectClient 同宽同布局的路由级骨架 */
export default function ProjectsLoading() {
  return (
    <div>
      <div className="min-h-screen z-1 flex flex-col bg-[rgb(var(--bg)/0.8)] overflow-hidden">
        <BgOverlay />
        <main className="flex-1 w-full max-w-7xl mx-auto px-4 py-1 lg:py-3 relative z-10">
          {/* 搜索和筛选栏 */}
          <div className="mb-2 lg:mb-4 flex items-center justify-between">
            <div className="relative flex-1 max-w-[94%] min-w-[140px]">
              <SkeletonBlock className="h-10 w-full rounded-lg border border-[rgb(var(--border))]" />
            </div>
            <SkeletonBlock className="ml-2 h-10 w-20 shrink-0 rounded-lg border border-[rgb(var(--border))]" />
          </div>

          <ProjectSkeleton largeCount={3} smallCount={4} />
        </main>
      </div>
    </div>
  )
}
