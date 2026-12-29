/**
 * 文件域派生工具：配置来源统一是 lib/config.ts（其上游是 config/domains.json）。
 */
import { FILE_BASE as CONFIG_FILE_BASE, FILE_ORIGIN, LEGACY_FILE_ORIGINS } from './config'

export const FILE_BASE = CONFIG_FILE_BASE
export { FILE_ORIGIN }

/** 本站受管文件 Origin 集合：当前文件域 + 迁移期旧文件域 */
export const MANAGED_FILE_ORIGINS = new Set<string>()

function addOrigin(origin: string) {
  const value = origin.trim()
  if (!value) return
  try {
    MANAGED_FILE_ORIGINS.add(new URL(value).origin)
  } catch {
    // 忽略非法配置
  }
}

addOrigin(FILE_ORIGIN)
addOrigin(FILE_ORIGIN.replace('://', '://www.'))
for (const legacy of LEGACY_FILE_ORIGINS) {
  addOrigin(legacy)
}

export function isManagedFileOrigin(origin: string): boolean {
  return MANAGED_FILE_ORIGINS.has(origin)
}

/** 判断 URL 是否指向本站文件服务（相对路径按当前文件域解析） */
export function isManagedFileUrl(url?: string | null): boolean {
  if (!url) return false
  try {
    return MANAGED_FILE_ORIGINS.has(new URL(url, FILE_BASE).origin)
  } catch {
    return false
  }
}
