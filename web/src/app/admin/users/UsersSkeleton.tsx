import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

const ROW_COUNT = 6

/**
 * 与用户管理列表同构的骨架：
 * - 桌面端沿用 12 列网格（序号1 / 用户信息2 / 账号信息2 / 注册时间2 / 最近登录1 / 地址2 / 管理员1 / 操作1）
 * - 移动端沿用头像 + 昵称/用户名 + 右侧开关与操作按钮的布局
 */
export default function UsersSkeleton() {
  return (
    <SkeletonGroup label="正在加载用户列表">
      {/* 桌面端列表表头 */}
      <div className="hidden lg:grid grid-cols-12 gap-4 px-4 sm:px-6 py-4 text-sm font-medium text-[rgb(var(--muted))] border-b border-[rgb(var(--border))]">
        <div className="col-span-1">序号</div>
        <div className="col-span-2">用户信息</div>
        <div className="col-span-2">账号信息</div>
        <div className="col-span-2">注册时间</div>
        <div className="col-span-1">最近登录</div>
        <div className="col-span-2">地址</div>
        <div className="col-span-1">管理员</div>
        <div className="col-span-1">操作</div>
      </div>

      <ul className="lg:divide-y lg:divide-[rgb(var(--border))]/30">
        {Array.from({ length: ROW_COUNT }).map((_, index) => (
          <li
            key={index}
            className={`px-3 sm:px-4 lg:px-6 py-3 sm:py-4 ${
              index > 0 ? 'lg:border-t-0 border-t border-[rgb(var(--border))]/30' : ''
            }`}
          >
            {/* 移动端布局 */}
            <div className="lg:hidden">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-3 flex-1 min-w-0">
                  <SkeletonBlock className="relative w-10 h-10 rounded-full shrink-0" />
                  <div className="min-w-0 flex-1 space-y-1.5">
                    <SkeletonBlock className="h-4 w-24 max-w-full" />
                    <SkeletonBlock className="h-3 w-16 max-w-full" />
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <SkeletonBlock className="h-5 w-10 rounded-full shrink-0" />
                  <SkeletonBlock className="h-7 w-7 rounded-full shrink-0" />
                  <SkeletonBlock className="h-7 w-7 rounded-full shrink-0" />
                  <SkeletonBlock className="h-7 w-7 rounded-full shrink-0" />
                </div>
              </div>
            </div>

            {/* 桌面端布局 */}
            <div className="hidden lg:grid grid-cols-12 gap-4 items-center">
              {/* 序号 */}
              <div className="col-span-1">
                <SkeletonBlock className="h-4 w-4" />
              </div>

              {/* 用户信息 */}
              <div className="col-span-2 flex items-center gap-3">
                <SkeletonBlock className="w-10 h-10 rounded-full shrink-0" />
                <div className="min-w-0 flex-1 space-y-1.5">
                  <SkeletonBlock className="h-4 w-24 max-w-full" />
                  <SkeletonBlock className="h-3 w-16 max-w-full" />
                </div>
              </div>

              {/* 账号信息 */}
              <div className="col-span-2 flex items-center gap-2">
                <SkeletonBlock className="h-4 w-4 shrink-0" />
                <SkeletonBlock className="h-4 w-full max-w-[9rem]" />
              </div>

              {/* 注册时间 */}
              <div className="col-span-2 flex items-center gap-2">
                <SkeletonBlock className="h-4 w-4 shrink-0" />
                <SkeletonBlock className="h-4 w-full max-w-[10rem]" />
              </div>

              {/* 最近登录 */}
              <div className="col-span-1 flex items-center gap-2">
                <SkeletonBlock className="h-4 w-4 shrink-0" />
                <SkeletonBlock className="h-4 w-10" />
              </div>

              {/* 地址 */}
              <div className="col-span-2 flex items-center gap-2">
                <SkeletonBlock className="h-4 w-4 shrink-0" />
                <SkeletonBlock className="h-4 w-full max-w-[8rem]" />
              </div>

              {/* 管理员开关 */}
              <div className="col-span-1 flex items-center">
                <SkeletonBlock className="h-5 w-10 rounded-full" />
              </div>

              {/* 操作按钮 */}
              <div className="col-span-1 flex items-center gap-2">
                <SkeletonBlock className="h-7 w-7 rounded-full" />
                <SkeletonBlock className="h-7 w-7 rounded-full" />
              </div>
            </div>
          </li>
        ))}
      </ul>
    </SkeletonGroup>
  )
}
