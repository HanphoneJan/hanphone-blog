import { createMetadata } from '@/lib/seo-config'

export const revalidate = 300

export async function generateMetadata() {
  return createMetadata(
  '开源项目',
  '寒枫的开源项目仓库：启用了 GitHub Pages 的个人仓库与文档站点。',
  { path: '/opensource', keywords: ['开源项目', 'GitHub Pages', '仓库', '项目'] }
)
}

export default function OpenSourceLayout({
  children,
}: {
  children: React.ReactNode
}) {
  return <>{children}</>
}
