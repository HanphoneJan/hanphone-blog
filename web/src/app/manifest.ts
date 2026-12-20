import type { MetadataRoute } from 'next'
import { getSiteConfig } from '@/lib/site-config-server'

export default async function manifest(): Promise<MetadataRoute.Manifest> {
  const { seo } = await getSiteConfig()
  return {
    name: seo.name,
    short_name: seo.shortName || seo.name,
    description: seo.description,
    start_url: '/',
    display: 'standalone',
    theme_color: '#f8fafc',
    background_color: '#ffffff',
    categories: ['blog', 'social'],
    icons: [
      {
        src: '/icon-192x192.png',
        sizes: '192x192',
        type: 'image/png',
        purpose: 'any'
      },
      {
        src: '/icon-maskable-192x192.png',
        sizes: '192x192',
        type: 'image/png',
        purpose: 'maskable'
      },
      {
        src: '/icon-512x512.png',
        sizes: '512x512',
        type: 'image/png',
        purpose: 'any'
      },
      {
        src: '/icon-maskable-512x512.png',
        sizes: '512x512',
        type: 'image/png',
        purpose: 'maskable'
      }
    ]
  }
}
