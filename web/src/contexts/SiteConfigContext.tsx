'use client'

import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from 'react'
import { ENDPOINTS } from '@/lib/api'
import { DEFAULT_SITE_CONFIG, normalizeSiteConfig, type SiteConfig } from '@/lib/site-config'

interface SiteConfigContextValue {
  config: SiteConfig
  loading: boolean
  refresh: () => Promise<void>
  /** 兼容旧 hook 调用名 */
  refreshProfile: () => Promise<void>
}

const defaultValue: SiteConfigContextValue = {
  config: DEFAULT_SITE_CONFIG,
  loading: false,
  refresh: async () => {},
  refreshProfile: async () => {},
}

const SiteConfigContext = createContext<SiteConfigContextValue>(defaultValue)

export function SiteConfigProvider({
  initialConfig,
  children,
}: {
  initialConfig: SiteConfig
  children: ReactNode
}) {
  const [config, setConfig] = useState<SiteConfig>(() => normalizeSiteConfig(initialConfig))
  const [loading, setLoading] = useState(false)

  const load = useCallback(async () => {
    try {
      setLoading(true)
      const res = await fetch(ENDPOINTS.SITE_CONFIG, { cache: 'no-store' })
      if (!res.ok) throw new Error(`HTTP error! status: ${res.status}`)
      const json = await res.json()
      if (json?.code === 200 && json.data) {
        setConfig(normalizeSiteConfig(json.data))
      }
    } catch {
      // 保留服务端初始值 / 上一次成功数据，静默失败
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    load()
    const interval = setInterval(load, 30000)
    const onVisible = () => {
      if (document.visibilityState === 'visible') load()
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      clearInterval(interval)
      document.removeEventListener('visibilitychange', onVisible)
    }
  }, [load])

  return (
    <SiteConfigContext.Provider value={{ config, loading, refresh: load, refreshProfile: load }}>
      {children}
    </SiteConfigContext.Provider>
  )
}

export function useSiteConfig() {
  return useContext(SiteConfigContext)
}
