import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

/** 文库管理文件列表骨架：与真实文件表格（名称/类型/访问量/推荐/发布/操作）同构 */
export default function DocsSkeleton() {
  return (
    <SkeletonGroup label="文库加载中">
      <div
        className="bg-[rgb(var(--card))]/60 rounded-lg shadow overflow-hidden border border-[rgb(var(--border))] mt-3"
        style={{ backgroundColor: 'rgb(var(--card))', borderColor: 'rgb(var(--border))' }}
      >
        <div className="overflow-x-auto">
          <table className="min-w-full divide-y divide-slate-200/50" style={{ borderColor: 'rgb(var(--border))' }}>
            <thead className="bg-[rgb(var(--muted))]/60">
              <tr>
                <th className="px-4 py-2.5 text-left text-xs font-medium uppercase tracking-wider">名称</th>
                <th className="px-4 py-2.5 text-left text-xs font-medium uppercase tracking-wider hidden sm:table-cell">类型</th>
                <th className="px-4 py-2.5 text-center text-xs font-medium uppercase tracking-wider">访问量</th>
                <th className="px-4 py-2.5 text-center text-xs font-medium uppercase tracking-wider">推荐</th>
                <th className="px-4 py-2.5 text-center text-xs font-medium uppercase tracking-wider">发布</th>
                <th className="px-4 py-2.5 text-right text-xs font-medium uppercase tracking-wider">操作</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200/50" style={{ borderColor: 'rgb(var(--border))' }}>
              {[0, 1, 2, 3, 4, 5].map(row => (
                <tr key={row}>
                  <td className="px-4 py-3">
                    <div className="flex items-center gap-2">
                      <SkeletonBlock className="w-4 h-4 shrink-0 rounded" />
                      <div className="min-w-0 flex-1">
                        <SkeletonBlock className="h-4 w-32 sm:w-44 max-w-full" />
                        <SkeletonBlock className="h-3 w-48 max-w-full mt-1.5 hidden md:block" />
                      </div>
                    </div>
                  </td>
                  <td className="px-4 py-3 hidden sm:table-cell">
                    <SkeletonBlock className="h-3 w-10" />
                  </td>
                  <td className="px-4 py-3 text-center">
                    <SkeletonBlock className="h-3 w-6 mx-auto" />
                  </td>
                  <td className="px-4 py-3 text-center">
                    <SkeletonBlock className="h-4 w-4 rounded-full mx-auto" />
                  </td>
                  <td className="px-4 py-3 text-center">
                    <SkeletonBlock className="h-4 w-4 rounded-full mx-auto" />
                  </td>
                  <td className="px-4 py-3 text-right">
                    <div className="inline-flex items-center gap-1">
                      <SkeletonBlock className="h-6 w-6 rounded-full" />
                      <SkeletonBlock className="h-6 w-6 rounded-full" />
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </SkeletonGroup>
  )
}
