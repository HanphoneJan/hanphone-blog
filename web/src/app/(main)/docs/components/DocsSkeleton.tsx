import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

const SIDEBAR_WIDTHS = ['w-20', 'w-24', 'w-16', 'w-28', 'w-20']
const FILE_NAME_WIDTHS = ['w-2/3', 'w-1/2', 'w-3/5', 'w-2/5', 'w-3/4', 'w-1/2', 'w-3/5', 'w-2/3']

function SidebarSkeleton() {
  return (
    <aside className="hidden lg:flex flex-col shrink-0 border-r border-[rgb(var(--border))] bg-[rgb(var(--card)/0.3)] overflow-hidden w-56">
      <div className="flex items-center justify-between px-3 py-3 border-b border-[rgb(var(--border))] shrink-0">
        <div className="flex items-center gap-2">
          <SkeletonBlock className="w-4 h-4 shrink-0" />
          <SkeletonBlock className="h-4 w-8" />
        </div>
        <SkeletonBlock className="w-5 h-5 rounded" />
      </div>

      <nav className="flex-1 overflow-y-auto py-1 scrollbar-thin">
        {/* 根节点：全部文档 */}
        <div className="flex items-center gap-2 px-3 py-1.5 min-h-8">
          <span className="w-3 shrink-0" />
          <SkeletonBlock className="w-1 h-1 shrink-0 rounded-full" />
          <SkeletonBlock className="h-4 w-20" />
          <SkeletonBlock className="ml-auto h-3 w-4 shrink-0" />
        </div>

        {/* 顶层文件夹行 */}
        {SIDEBAR_WIDTHS.map((width, index) => (
          <div key={index} className="flex items-center">
            <span className="flex items-center justify-center w-5 h-5 shrink-0">
              <SkeletonBlock className="w-3 h-3" />
            </span>
            <div className="flex items-center gap-2 flex-1 min-w-0 px-1.5 py-1.5 min-h-8">
              <SkeletonBlock className="w-3.5 h-3.5 shrink-0" />
              <SkeletonBlock className={`h-4 ${width}`} />
              <SkeletonBlock className="ml-auto h-3 w-4 shrink-0" />
            </div>
          </div>
        ))}
      </nav>

      <div className="px-3 py-2 border-t border-[rgb(var(--border))] shrink-0">
        <SkeletonBlock className="h-3 w-16" />
      </div>
    </aside>
  )
}

function ToolbarSkeleton() {
  return (
    <div className="flex items-center gap-2 px-3 py-2 border-b border-[rgb(var(--border))] shrink-0">
      <SkeletonBlock className="lg:hidden w-7 h-7 shrink-0 rounded" />

      <div className="flex items-center gap-2 flex-wrap flex-1 min-w-0">
        {/* 搜索框 */}
        <div className="flex-1 min-w-[160px]">
          <SkeletonBlock className="h-[34px] w-full rounded-md" />
        </div>

        {/* 类型筛选 pill */}
        <div className="flex items-center gap-0.5 overflow-x-auto scrollbar-hide">
          {['w-10', 'w-11', 'w-10', 'w-9', 'w-12'].map((width, index) => (
            <SkeletonBlock key={index} className={`h-[26px] ${width} shrink-0 rounded`} />
          ))}
        </div>
      </div>
    </div>
  )
}

function DocListSkeleton() {
  return (
    <>
      {/* 列头 */}
      <div className="sticky top-0 z-10 flex items-center px-4 py-1.5 min-h-7 border-b border-[rgb(var(--border))]">
        <div className="flex-1">
          <SkeletonBlock className="h-3.5 w-10" />
        </div>
        <div className="hidden sm:block w-14">
          <SkeletonBlock className="h-3.5 w-8 mx-auto" />
        </div>
        <div className="hidden md:block w-24">
          <SkeletonBlock className="h-3.5 w-12 ml-auto" />
        </div>
        <div className="w-12" />
      </div>

      {/* 文件行：图标 + 名称 + 类型 + 日期 + 收藏 + 操作 */}
      {FILE_NAME_WIDTHS.map((width, index) => (
        <div
          key={index}
          className="flex items-center gap-3 px-4 h-10 border-b border-[rgb(var(--border))]"
        >
          <SkeletonBlock className="w-4 h-4 shrink-0" />
          <div className="flex-1 min-w-0">
            <SkeletonBlock className={`h-4 ${width}`} />
          </div>
          <div className="hidden sm:block w-14 shrink-0">
            <SkeletonBlock className="h-3 w-8 mx-auto" />
          </div>
          <div className="hidden md:block w-24 shrink-0">
            <SkeletonBlock className="h-3 w-16 ml-auto" />
          </div>
          <div className="shrink-0">
            <SkeletonBlock className="w-[22px] h-[22px] rounded" />
          </div>
          <div className="shrink-0">
            <SkeletonBlock className="w-[22px] h-[22px] rounded" />
          </div>
        </div>
      ))}
    </>
  )
}

/** 文库列表页骨架：与 DocsClient 的桌面侧边栏 + 工具栏 + 面包屑 + 文件列表同构 */
export default function DocsSkeleton() {
  return (
    <SkeletonGroup className="flex h-full docs-page" label="正在加载文库">
      <SidebarSkeleton />

      <div className="flex-1 flex flex-col min-w-0">
        <ToolbarSkeleton />

        <div className="flex-1 overflow-y-auto scrollbar-thin">
          <DocListSkeleton />
        </div>
      </div>
    </SkeletonGroup>
  )
}
