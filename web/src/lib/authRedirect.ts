/**
 * 登录/注册成功后的跳转目标校验。
 *
 * 只接受站内路径（以单个 `/` 开头），拒绝协议相对地址（`//evil.com`）、
 * 反斜杠、带协议的地址（`javascript:` / `https:`）以及控制字符。
 * 纯函数、无依赖，便于单测。
 */
export function getSafeRedirect(value: string | null | undefined, fallback = '/'): string {
  if (!value || typeof value !== 'string') return fallback

  // 控制字符（含换行、NUL 等）一律拒绝
  if (/[\u0000-\u001f\u007f]/.test(value)) return fallback

  // 必须以单个 / 开头，且不是 // 开头的协议相对地址
  if (!value.startsWith('/') || value.startsWith('//')) return fallback

  // 反斜杠在某些浏览器/路由里会被当成分隔符，直接拒绝
  if (value.includes('\\')) return fallback

  // 第一个 / 之前不能出现 :（挡住 javascript: / https: 等协议）
  const firstSlash = value.indexOf('/')
  if (value.slice(0, firstSlash).includes(':')) return fallback

  return value
}
