import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'

const cardStyle = {
  backgroundColor: 'rgb(var(--card))',
  borderColor: 'rgb(var(--border))',
}

const cardClassName =
  'bg-[rgb(var(--card))]/60 rounded-lg shadow overflow-hidden border border-[rgb(var(--border))]'

interface BlogFilesSkeletonProps {
  /** 与页面一致的移动端断点（<640px 使用移动列表，否则桌面表格） */
  mobile?: boolean
}

/** 博客文件管理列表骨架：桌面表格（名称/大小/修改时间/操作）与移动行式列表同构 */
export default function BlogFilesSkeleton({ mobile = false }: BlogFilesSkeletonProps) {
  if (mobile) {
    return (
      <SkeletonGroup label="文件列表加载中">
        <div className={cardClassName} style={cardStyle}>
          {[0, 1, 2, 3, 4, 5].map(row => (
            <div
              key={row}
              className="border-b border-[rgb(var(--border))]/30 p-3 last:border-0"
              style={{ borderColor: 'rgb(var(--border))' }}
            >
              <div className="flex items-center justify-between mb-2">
                <div className="flex items-center flex-1 min-w-0">
                  <SkeletonBlock className="h-5 w-5 mr-2 shrink-0 rounded" />
                  <SkeletonBlock className="h-4 w-32 max-w-full" />
                </div>
                <SkeletonBlock className="h-3 w-20 shrink-0 ml-2" />
              </div>

              <div className="flex justify-between items-center">
                <SkeletonBlock className="h-3 w-12" />
                <div className="flex gap-1 ml-2">
                  <SkeletonBlock className="h-6 w-6 rounded-full" />
                  <SkeletonBlock className="h-6 w-6 rounded-full" />
                  <SkeletonBlock className="h-6 w-6 rounded-full" />
                </div>
              </div>
            </div>
          ))}
        </div>
      </SkeletonGroup>
    )
  }

  return (
    <SkeletonGroup label="文件列表加载中">
      <div className={cardClassName} style={cardStyle}>
        <table className="min-w-full divide-y divide-slate-200/50" style={{ borderColor: 'rgb(var(--border))' }}>
          <thead className="bg-[rgb(var(--muted))]/60">
            <tr>
              <th
                scope="col"
                className="px-4 py-2.5 text-left text-xs font-medium text-[rgb(var(--text))] uppercase tracking-wider"
              >
                名称
              </th>
              <th
                scope="col"
                className="px-4 py-2.5 text-left text-xs font-medium text-[rgb(var(--text))] uppercase tracking-wider hidden md:table-cell"
              >
                大小
              </th>
              <th
                scope="col"
                className="px-4 py-2.5 text-left text-xs font-medium text-[rgb(var(--text))] uppercase tracking-wider"
              >
                修改时间
              </th>
              <th
                scope="col"
                className="px-4 py-2.5 text-right text-xs font-medium text-[rgb(var(--text))] uppercase tracking-wider"
              >
                操作
              </th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-200/50" style={{ borderColor: 'rgb(var(--border))' }}>
            {[0, 1, 2, 3, 4, 5].map(row => (
              <tr key={row}>
                <td className="px-4 py-3 whitespace-nowrap">
                  <div className="flex items-center">
                    <SkeletonBlock className="h-4 w-4 mr-2 shrink-0 rounded" />
                    <SkeletonBlock className="h-4 w-40 max-w-[50vw]" />
                  </div>
                </td>
                <td className="px-4 py-3 whitespace-nowrap hidden md:table-cell">
                  <SkeletonBlock className="h-3 w-14" />
                </td>
                <td className="px-4 py-3 whitespace-nowrap">
                  <SkeletonBlock className="h-3 w-32 sm:w-40" />
                </td>
                <td className="px-4 py-3 whitespace-nowrap text-right">
                  <div className="inline-flex items-center justify-end gap-1.5">
                    <SkeletonBlock className="h-6 w-6 rounded-full" />
                    <SkeletonBlock className="h-6 w-6 rounded-full" />
                    <SkeletonBlock className="h-6 w-6 rounded-full" />
                  </div>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </SkeletonGroup>
  )
}
