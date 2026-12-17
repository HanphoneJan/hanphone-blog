import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

const SOURCE_ROW_COUNT = 6
const RUN_ROW_COUNT = 5

/** 信源表骨架：保留表格容器与表头，行内容按 5 列同构 */
export function InsightSourcesSkeleton() {
  return (
    <SkeletonGroup
      className="overflow-x-auto rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))] mb-6"
      label="正在加载信源列表"
    >
      <table className="w-full text-sm" aria-hidden="true">
        <thead>
          <tr className="text-left text-[rgb(var(--text-muted))] border-b border-[rgb(var(--border))]">
            <th className="px-4 py-3 font-medium">信源</th>
            <th className="px-4 py-3 font-medium">状态</th>
            <th className="px-4 py-3 font-medium">条目数</th>
            <th className="px-4 py-3 font-medium">最后成功</th>
            <th className="px-4 py-3 font-medium">最后错误</th>
          </tr>
        </thead>
        <tbody>
          {Array.from({ length: SOURCE_ROW_COUNT }).map((_, index) => (
            <tr key={index} className="border-b border-[rgb(var(--border))] last:border-0">
              <td className="px-4 py-3">
                <SkeletonBlock className="h-4 w-28 max-w-full" />
                <SkeletonBlock className="mt-1.5 h-3 w-20 max-w-full" />
              </td>
              <td className="px-4 py-3">
                <div className="flex items-center gap-1.5">
                  <SkeletonBlock className="h-4 w-4 rounded-full shrink-0" />
                  <SkeletonBlock className="h-4 w-12" />
                </div>
              </td>
              <td className="px-4 py-3">
                <SkeletonBlock className="h-4 w-8" />
              </td>
              <td className="px-4 py-3">
                <SkeletonBlock className="h-4 w-32 max-w-full" />
              </td>
              <td className="px-4 py-3 max-w-[22rem]">
                <SkeletonBlock className="h-4 w-40 max-w-full" />
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </SkeletonGroup>
  )
}

/** 采集记录表骨架：保留卡片、表头与底部分页栏 */
export function InsightRunsSkeleton() {
  return (
    <SkeletonGroup
      className="overflow-x-auto rounded-xl border border-[rgb(var(--border))] bg-[rgb(var(--card))]"
      label="正在加载采集记录"
    >
      <table className="w-full text-sm" aria-hidden="true">
        <thead>
          <tr className="text-left text-[rgb(var(--text-muted))] border-b border-[rgb(var(--border))]">
            <th className="px-4 py-3 font-medium">开始时间</th>
            <th className="px-4 py-3 font-medium">触发方式</th>
            <th className="px-4 py-3 font-medium">结果</th>
            <th className="px-4 py-3 font-medium">明细</th>
          </tr>
        </thead>
        <tbody>
          {Array.from({ length: RUN_ROW_COUNT }).map((_, index) => (
            <tr key={index} className="border-b border-[rgb(var(--border))] last:border-0">
              <td className="px-4 py-3">
                <SkeletonBlock className="h-4 w-36 max-w-full" />
              </td>
              <td className="px-4 py-3">
                <SkeletonBlock className="h-4 w-8" />
              </td>
              <td className="px-4 py-3">
                <SkeletonBlock className="h-4 w-10" />
              </td>
              <td className="px-4 py-3 max-w-[24rem]">
                <SkeletonBlock className="h-4 w-full max-w-[20rem]" />
              </td>
            </tr>
          ))}
        </tbody>
      </table>
      <div className="flex flex-wrap items-center justify-between gap-3 px-4 py-3 border-t border-[rgb(var(--border))]">
        <div className="flex items-center gap-2">
          <SkeletonBlock className="h-4 w-8" />
          <SkeletonBlock className="h-7 w-12 rounded-lg" />
          <SkeletonBlock className="h-4 w-4" />
        </div>
        <div className="flex items-center gap-1">
          {[0, 1, 291, 31].map((key) => (
            <SkeletonBlock key={key} className="h-8 w-8 rounded-lg" />
          ))}
        </div>
        <SkeletonBlock className="h-4 w-20" />
      </div>
    </SkeletonGroup>
  )
}
