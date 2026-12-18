/**
 * 后台鉴权重定向的纯函数工具。
 * 不依赖任何运行时环境，便于在客户端组件与测试中复用。
 */

/** 构造带 next 参数的登录地址，使用 encodeURIComponent 保证 pathname 安全。 */
export function buildLoginUrl(pathname: string): string {
  return '/login?next=' + encodeURIComponent(pathname || '/admin')
}

/** 构造「无管理员权限」错误页地址。 */
export function buildNoAdminErrorUrl(): string {
  return '/error?message=' + encodeURIComponent('您没有管理员权限，无法访问管理页面')
}
