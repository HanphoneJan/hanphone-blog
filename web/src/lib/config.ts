/**
 * Web 端运行时配置的唯一入口。
 *
 * 线上站点/API/文件域全部来自 config/domains.json 生成的 domains.generated.ts；
 * 只有本地开发 (NODE_ENV=development) 才回退到 localhost 服务。
 * 业务代码不要再直接读 NEXT_PUBLIC_*。
 */
import { DOMAINS } from './domains.generated'

const isDev = process.env.NODE_ENV === 'development'

function trimSlash(value: string): string {
  return value.replace(/\/+$/, '')
}

export const DOMAIN_CONFIG = DOMAINS
export const SITE_URL = trimSlash(isDev ? 'http://localhost:3000' : DOMAINS.site)
export const PRIMARY_DOMAIN = new URL(SITE_URL).host
export const PUBLIC_API_BASE = trimSlash(isDev ? 'http://localhost:8090' : DOMAINS.api)
/** 服务端 SSR/BFF 请求优先走内网 8090（无 /api 前缀） */
export const SERVER_API_BASE = trimSlash(
  process.env.API_INTERNAL_BASE_URL || PUBLIC_API_BASE,
)
export const NEXT_API_BASE = trimSlash(
  isDev ? 'http://localhost:3000/next-api' : DOMAINS.nextApi,
)
export const FILE_BASE = trimSlash(isDev ? 'http://localhost:4000' : DOMAINS.file)
export const FILE_ORIGIN = new URL(FILE_BASE).origin
export const LEGACY_FILE_ORIGINS: readonly string[] = DOMAINS.fileLegacy
export const UPDATE_POLICY_URL = DOMAINS.updatePolicy
export const CHAT_API_BASE = DOMAINS.chatApi
