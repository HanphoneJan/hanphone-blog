import Header from '@/components/Header'
import BackgroundImage from '@/components/BackgroundImage'
import Live2DWidget from '@/components/Live2DWidget'
import FloatingChat from '@/components/FloatingChat'
import { ChatNotifyProvider } from '@/contexts/ChatNotifyProvider'
import { BookmarkProvider } from '@/contexts/BookmarkContext'
import { WebsiteJsonLd, PersonJsonLd } from '@/components/JsonLd'
import { Metadata } from 'next'
import { SITE_URL } from '@/lib/seo-config'
import { getSiteConfig } from '@/lib/site-config-server'
import { PageTransition } from '@/components/shared/PageTransition'
import { LoadingBar } from '@/components/shared/LoadingBar'
import { ScrollReset } from './components/ScrollReset'
import VisitTracker from '@/components/VisitTracker'
import SkeletonPreviewToggle from '@/components/shared/SkeletonPreviewToggle'

export const revalidate = 300

export async function generateMetadata(): Promise<Metadata> {
  const { seo } = await getSiteConfig()
  const title = `${seo.name} | ${seo.author.name}的博客`
  return {
    description: seo.description,
    keywords: [...seo.keywords],
    authors: [{ name: seo.author.name }],
    openGraph: {
      title,
      description: seo.description,
      type: 'website',
      url: SITE_URL,
      siteName: seo.name,
      locale: seo.locale,
    },
    twitter: {
      card: 'summary_large_image',
      title,
      description: seo.description,
      creator: seo.social.twitter || undefined,
    },
    robots: {
      index: true,
      follow: true,
    },
  }
}

export default function MainLayout({
  children
}: Readonly<{
  children: React.ReactNode
}>) {
  return (
    <ChatNotifyProvider>
      <BookmarkProvider>
        <div className="flex flex-col min-h-screen">
          {/* 结构化数据 - SEO优化 */}
          <WebsiteJsonLd />
          <PersonJsonLd />

          {/* 全局加载进度条 */}
          <LoadingBar />

          {/* 路由变化时重置滚动（popstate 后退/前进除外） */}
          <ScrollReset />

          <Header />

          <div className="main-content flex-1 flex flex-col min-h-0 pt-14">
            {/* 背景图：默认 WebP/JPEG，支持 localStorage 自定义 */}
            <BackgroundImage />
            <PageTransition>
              {children}
            </PageTransition>
          </div>
          <Live2DWidget />
          <FloatingChat />
          <VisitTracker />
          {process.env.NODE_ENV !== 'production' && <SkeletonPreviewToggle />}
        </div>
      </BookmarkProvider>
    </ChatNotifyProvider>
  )
}
