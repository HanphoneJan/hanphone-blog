/**
 * 对外文件域的唯一配置入口。
 *
 * 构建时由 NEXT_PUBLIC_FILE_BASE_URL 注入（不带结尾斜杠）；未配置时用本地
 * admin-file 地址。其它模块不要再直接读 process.env 拼文件域。
 */
const rawBase = (process.env.NEXT_PUBLIC_FILE_BASE_URL || 'http://localhost:4000').trim()

export const FILE_BASE_URL = rawBase.replace(/\/+$/, '')
export const FILE_ORIGIN = new URL(FILE_BASE_URL).origin

/**
 * 本站受管文件 Origin 集合：当前文件域 + 迁移期旧文件域（兼容库里的旧 URL 和未刷新缓存）。
 * 旧域过渡结束后只需清空 NEXT_PUBLIC_LEGACY_FILE_ORIGINS，不改代码。
 */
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
for (const legacy of (process.env.NEXT_PUBLIC_LEGACY_FILE_ORIGINS || '').split(',')) {
  addOrigin(legacy)
}

export function isManagedFileOrigin(origin: string): boolean {
  return MANAGED_FILE_ORIGINS.has(origin)
}

/** 判断 URL 是否指向本站文件服务（相对路径按当前文件域解析） */
export function isManagedFileUrl(url?: string | null): boolean {
  if (!url) return false
  try {
    return MANAGED_FILE_ORIGINS.has(new URL(url, FILE_BASE_URL).origin)
  } catch {
    return false
  }
}
