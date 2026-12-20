'use client'

import { useMemo } from 'react'
import { useSiteConfig } from '@/contexts/SiteConfigContext'
import type {
  SiteFooterConfig,
  SiteLinkItem,
  SiteProfile,
  SiteSeoConfig,
  SocialLink,
} from '@/lib/site-config'

export interface PersonalProfileData {
  profile: SiteProfile
  socialLinks: SocialLink[]
  externalLinks: Record<string, SiteLinkItem>
  internalLinks: Record<string, SiteLinkItem>
  footer: SiteFooterConfig
  seo: SiteSeoConfig
}

/**
 * 从后端 `/site-config` 获取站点展示配置（Provider 统一拉取，30 秒内自动更新）。
 */
export function usePersonalProfile(): PersonalProfileData & { refresh: () => void } {
  const { config, refresh } = useSiteConfig()
  return useMemo(
    () => ({
      profile: config.profile,
      socialLinks: config.socialLinks,
      externalLinks: config.externalLinks,
      internalLinks: config.internalLinks,
      footer: config.footer,
      seo: config.seo,
      refresh,
    }),
    [config, refresh]
  )
}
