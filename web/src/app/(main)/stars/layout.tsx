import { createMetadata } from '@/lib/seo-config'

export const revalidate = 300

export async function generateMetadata() {
  return createMetadata(
  'GitHub Stars',
  '寒枫的 GitHub Stars 收藏夹：精选开源仓库，支持搜索、标签筛选与排序。',
  { path: '/stars', keywords: ['GitHub Stars', '开源项目', '收藏', 'GitHub'] }
)
}

export default function StarsLayout({
  children,
}: {
  children: React.ReactNode
}) {
  return <>{children}</>
}
