import type { Metadata, Viewport } from 'next'
import '@fontsource-variable/noto-serif-sc'
import { UserProvider } from '@/contexts/UserContext'
import { ThemeProvider } from '@/contexts/ThemeProvider'
import { SiteConfigProvider } from '@/contexts/SiteConfigContext'
import FontGate from '@/components/FontGate'
import './globals.css'
import { SITE_URL } from '@/lib/seo-config'
import { getSiteConfig } from '@/lib/site-config-server'

export const revalidate = 300

export async function generateMetadata(): Promise<Metadata> {
  const { seo } = await getSiteConfig()
  const title = `${seo.name} | ${seo.author.name}的博客`
  const ogTitle = `${seo.name} - ${seo.author.alternateName || seo.author.name}`

  return {
    metadataBase: new URL(SITE_URL),
    applicationName: seo.name,
    appleWebApp: {
      capable: true,
      statusBarStyle: 'default',
      title: seo.name,
    },
    title: {
      default: title,
      template: `%s`,
    },
    description: seo.description,
    keywords: [...seo.keywords],
    authors: [{ name: seo.author.name, url: SITE_URL }],
    creator: seo.author.name,
    publisher: seo.author.name,
    formatDetection: {
      email: false,
      address: false,
      telephone: false,
    },
    openGraph: {
      type: 'website',
      locale: seo.locale,
      url: SITE_URL,
      siteName: seo.name,
      title: ogTitle,
      description: seo.description,
      images: [
        {
          url: `${SITE_URL}${seo.images.ogImage}`,
          width: 1200,
          height: 630,
          alt: seo.name,
        },
      ],
    },
    twitter: {
      card: 'summary_large_image',
      title: ogTitle,
      description: seo.description,
      images: [`${SITE_URL}${seo.images.ogImage}`],
      creator: seo.social.twitter || undefined,
    },
    robots: {
      index: true,
      follow: true,
      googleBot: {
        index: true,
        follow: true,
        'max-video-preview': -1,
        'max-image-preview': 'large',
        'max-snippet': -1,
      },
    },
    alternates: {
      canonical: SITE_URL,
      types: {
        'application/rss+xml': `${SITE_URL}/rss.xml`,
      },
    },
    bookmarks: [SITE_URL],
    category: seo.category,
  }
}

export const viewport: Viewport = {
  width: 'device-width',
  initialScale: 1.0,
  themeColor: '#f8fafc',
}

export default async function RootLayout({
  children
}: Readonly<{
  children: React.ReactNode
}>) {
  const siteConfig = await getSiteConfig()
  const backgroundImageUrl = '/background.webp'

  return (
    <html lang={siteConfig.seo.language} suppressHydrationWarning>
      <head>
        <meta name="color-scheme" content="light dark" />
        {/* 防主题闪烁：hydration 前给 <html> 加主题类，属性与 React 期望不同，
            由 <html suppressHydrationWarning> 抑制这条属性 mismatch 警告。 */}
        <script
          dangerouslySetInnerHTML={{
            __html: `(function(){try{var t=localStorage.getItem('theme')||(window.matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light');var el=document.documentElement;el.classList.remove('dark','light','theme-macaron','theme-cyber');if(t==='dark')el.classList.add('dark');else if(t==='light')el.classList.add('light');else if(t==='macaron')el.classList.add('theme-macaron');else if(t==='cyber')el.classList.add('theme-cyber');}catch(e){}})();`,
          }}
        />
        <noscript>
          <style>{'html.fonts-loading body,html.fonts-loading body *{color:inherit !important;-webkit-text-fill-color:initial !important}'}</style>
        </noscript>
        <link
          rel="preload"
          href={backgroundImageUrl}
          as="image"
        />
        <link
          rel="alternate"
          type="application/rss+xml"
          title={`${siteConfig.seo.name} - RSS Feed`}
          href={`${SITE_URL}/rss.xml`}
        />
      </head>
      <body className="min-h-screen">
        <FontGate />
        <SiteConfigProvider initialConfig={siteConfig}>
          <ThemeProvider>
            <UserProvider>
              <main>{children}</main>
            </UserProvider>
          </ThemeProvider>
        </SiteConfigProvider>
      </body>
    </html>
  )
}
