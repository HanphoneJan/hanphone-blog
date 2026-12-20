import type { Metadata } from 'next'
import { createMetadata } from '@/lib/seo-config'

export const revalidate = 300

export async function generateMetadata() {
  return createMetadata(
  '桌面版登录',
  '将网页登录状态授权给云林有风桌面客户端。',
  { noIndex: true }
)
}

export default function DesktopLoginLayout({ children }: { children: React.ReactNode }) {
  return children
}
