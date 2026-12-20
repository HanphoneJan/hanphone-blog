import { normalizeSiteConfig, DEFAULT_SITE_CONFIG, type SiteConfig } from '@/lib/site-config'

/**
 * 服务端读取站点配置（SSR / generateMetadata / RSS）。
 * 优先走内网后端（直连 8090，无 /api 前缀），否则回落到公网 API。
 */
function apiBase(): string {
  const internal = process.env.API_INTERNAL_BASE_URL?.trim()
  if (internal) return internal.replace(/\/api\/?$/, '').replace(/\/$/, '')
  return (process.env.NEXT_PUBLIC_API_BASE_URL || 'http://localhost:8090/api').replace(/\/$/, '')
}

export async function getSiteConfig(): Promise<SiteConfig> {
  try {
    const res = await fetch(`${apiBase()}/site-config`, {
      next: { revalidate: 300 },
    })
    if (!res.ok) throw new Error(`HTTP error! status: ${res.status}`)
    const json = await res.json()
    if (json?.code === 200 && json.data) {
      return normalizeSiteConfig(json.data)
    }
    return normalizedFallback()
  } catch (error) {
    console.error('Failed to fetch site config:', error)
    return normalizedFallback()
  }
}

function normalizedFallback(): SiteConfig {
  return normalizeSiteConfig(DEFAULT_SITE_CONFIG)
}
