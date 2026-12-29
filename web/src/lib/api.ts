// API接口地址配置
// 通过环境变量读取，需在 .env 文件中配置
// NEXT_PUBLIC_API_BASE_URL: API 基础地址
// NEXT_PUBLIC_NEXT_API_BASE_URL: Next.js API 地址
// NEXT_PUBLIC_FILE_BASE_URL: 文件服务基础地址（唯一配置入口，见 lib/fileUrl.ts）
import { FILE_BASE_URL } from './fileUrl'

export const API_BASE_URL = process.env.NEXT_PUBLIC_API_BASE_URL || 'http://localhost:8090/api'
export const NEXT_API_BASE_URL = process.env.NEXT_PUBLIC_NEXT_API_BASE_URL || 'http://localhost:8090/next-api'
export const PICTURE_BASE_URL = FILE_BASE_URL

// 通过修改ENDPOINTS可以修改API接口路径
export const ENDPOINTS = {
  LOGIN: `${API_BASE_URL}/login`,
  REGISTER: `${API_BASE_URL}/register`,
  SEARCH: `${API_BASE_URL}/search`,
  BLOG: `${API_BASE_URL}/blog`,
  BLOGS: `${API_BASE_URL}/blogs`,
  PROJECTS: `${API_BASE_URL}/projects`,
  PROJECT_DETAIL: (id: number) => `${API_BASE_URL}/projects/${id}`,
  PROJECT_SEARCH: `${API_BASE_URL}/projects/search`,
  RECOMMEND_PROJECT_LIST: `${API_BASE_URL}/getRecommendProjectList`,
  STARS: `${API_BASE_URL}/stars`,
  OPENSOURCE: `${API_BASE_URL}/opensource`,
  FRIENDLINKS: `${API_BASE_URL}/friendLinks`,
  FRIENDLINKS_APPLY: `${API_BASE_URL}/friendLinks/apply`,
  RECOMMEND_BLOG_LIST: `${API_BASE_URL}/getRecommendBlogList`,
  RECOMMEND_ESSAY_LIST: `${API_BASE_URL}/getRecommendEssayList`,
  SITE_STATS: `${API_BASE_URL}/site-stats`,
  TYPE_LIST: `${API_BASE_URL}/getTypeList`,
  TAG_LIST: `${API_BASE_URL}/getTagList`,
  FULL_TYPE_LIST: `${API_BASE_URL}/getFullTypeList`,
  FULL_TAG_LIST: `${API_BASE_URL}/getFullTagList`,
  TYPE_BLOGS: (id: number) => `${API_BASE_URL}/types/${id}`,
  TAG_BLOGS: (id: number) => `${API_BASE_URL}/tags/${id}`,
  MESSAGES: `${API_BASE_URL}/messages`,
  ESSAYS: `${API_BASE_URL}/essays`,
  ESSAY_DETAIL: (id: number) => `${API_BASE_URL}/essays/${id}`,
  ESSAY_COMMENTS: (id: number) => `${API_BASE_URL}/essays/${id}/comments`,
  ESSAY_SEARCH: `${API_BASE_URL}/essays/search`,
  RECOMMEND_BLOGS: `${API_BASE_URL}/getRecommendBlogList`,
  RANDOM_BLOGS: `${API_BASE_URL}/blogs/random`,
  ARCHIVE_BLOGS: `${API_BASE_URL}/archiveBlog`,
  BLOG_PREV: (id: number) => `${API_BASE_URL}/blog/${id}/prev`,
  BLOG_NEXT: (id: number) => `${API_BASE_URL}/blog/${id}/next`,
  UPLOAD_BLOG_IMAGE: `${API_BASE_URL}/upload/blogs`,
  COMMENTS: `${API_BASE_URL}/comments`,
  GET_VISIT_COUNT: `${API_BASE_URL}/visit-count`,
  VISIT_TRACK: `${API_BASE_URL}/visit/track`,
  FILE: {
    UPLOAD: `${PICTURE_BASE_URL}/upload/`,
    UPLOAD_BATCH: `${PICTURE_BASE_URL}/upload/batch`,
    DELETE: `${PICTURE_BASE_URL}/delete/`,
    GET_FILE: `${PICTURE_BASE_URL}/file/`,
    GET_FILES: `${PICTURE_BASE_URL}/files/`,
    DIRECTORY: `${PICTURE_BASE_URL}/directory/`,
    AVATAR_UPLOAD: `${PICTURE_BASE_URL}/upload/avatar`,
    /** 公开图片上传（未登录可用，仅图片，限流更严） */
    PUBLIC_IMAGE_UPLOAD: `${PICTURE_BASE_URL}/upload/public-image`
  },
  CHAT: {
    POST_PRIVATE_MESSAGES: `${NEXT_API_BASE_URL}/postPrivateMessages`,
    GET_PRIVATE_MESSAGES: `${NEXT_API_BASE_URL}/getPrivateMessages`,
    GETUSER: `${NEXT_API_BASE_URL}/user`
  },
  DOCS: `${API_BASE_URL}/docs`,
  DOC_DETAIL: (docId: string) => `${API_BASE_URL}/docs/${docId}`,
  DOC_VIEW: (docId: string) => `${API_BASE_URL}/docs/${docId}/view`,
  DOCS_HOT: `${API_BASE_URL}/docs/hot`,
  DOCS_RECOMMENDED: `${API_BASE_URL}/docs/recommended`,
  SITE_CONFIG: `${API_BASE_URL}/site-config`,
  // 站内通知（均需登录，apiClient 会自动带 Token）
  NOTIFICATIONS: {
    LIST: (page = 1, size = 20) => `${API_BASE_URL}/notifications?page=${page}&size=${size}`,
    UNREAD_COUNT: `${API_BASE_URL}/notifications/unread-count`,
    READ: (id: number) => `${API_BASE_URL}/notifications/${id}/read`,
    READ_ALL: `${API_BASE_URL}/notifications/read-all`
  },
  // 收藏（均需登录）
  BOOKMARKS: {
    LIST: (type?: BookmarkType) =>
      `${API_BASE_URL}/bookmarks${type ? `?type=${encodeURIComponent(type)}` : ''}`,
    STATUS: (type: BookmarkType, key: string) =>
      `${API_BASE_URL}/bookmarks/status?type=${encodeURIComponent(type)}&key=${encodeURIComponent(key)}`,
    ADD: `${API_BASE_URL}/bookmarks`,
    REMOVE: (type: BookmarkType, key: string) =>
      `${API_BASE_URL}/bookmarks/${encodeURIComponent(type)}/${encodeURIComponent(key)}`
  },
  // 洞察（热点聚合）
  HOT: {
    OVERVIEW: `${API_BASE_URL}/hot/overview`,
    FEED: (category?: string, limit = 40) =>
      `${API_BASE_URL}/hot/feed?limit=${limit}${category ? `&category=${encodeURIComponent(category)}` : ''}`,
    SOURCES: `${API_BASE_URL}/hot/sources`,
    LEADERBOARDS: (modality: string) =>
      `${API_BASE_URL}/hot/leaderboards?modality=${encodeURIComponent(modality)}`,
    BENCHMARKS: `${API_BASE_URL}/hot/benchmarks`,
    MODELS: (opts: { q?: string; vendor?: string; sort?: string; limit?: number; normalized?: boolean } = {}) => {
      const params = new URLSearchParams()
      if (opts.q) params.set('q', opts.q)
      if (opts.vendor) params.set('vendor', opts.vendor)
      if (opts.sort) params.set('sort', opts.sort)
      params.set('limit', String(opts.limit ?? 30))
      params.set('normalized', opts.normalized === false ? 'false' : 'true')
      return `${API_BASE_URL}/hot/models?${params.toString()}`
    },
    VENDORS: `${API_BASE_URL}/hot/vendors`,
    MODEL: (key: string) => `${API_BASE_URL}/hot/models/${encodeURIComponent(key)}`,
    COMPARE: (keys: string[]) =>
      `${API_BASE_URL}/hot/models/compare?keys=${keys.map(encodeURIComponent).join(',')}`,
    LEADERBOARD_TREND: (modality: string, days = 30, top = 5) =>
      `${API_BASE_URL}/hot/leaderboards/trend?modality=${encodeURIComponent(modality)}&days=${days}&top=${top}`,
    MODEL_TREND: (key: string, days = 30) =>
      `${API_BASE_URL}/hot/models/${encodeURIComponent(key)}/trend?days=${days}`,
    ADMIN_SOURCES: `${API_BASE_URL}/admin/hot/sources`,
    ADMIN_RUNS: `${API_BASE_URL}/admin/hot/runs`,
    ADMIN_RUNS_PAGE: (opts: {
      page?: number
      size?: number
      triggerType?: string
      result?: string
      q?: string
      from?: string
      to?: string
      order?: string
    } = {}) => {
      const params = new URLSearchParams()
      params.set('page', String(opts.page ?? 0))
      params.set('size', String(opts.size ?? 10))
      if (opts.triggerType) params.set('triggerType', opts.triggerType)
      if (opts.result) params.set('result', opts.result)
      if (opts.q) params.set('q', opts.q)
      if (opts.from) params.set('from', opts.from)
      if (opts.to) params.set('to', opts.to)
      if (opts.order) params.set('order', opts.order)
      return `${API_BASE_URL}/admin/hot/runs/page?${params.toString()}`
    },
    ADMIN_REBUILD_NORMALIZATION: (dryRun: boolean) =>
      `${API_BASE_URL}/admin/hot/models/rebuild-normalization?dryRun=${dryRun ? 'true' : 'false'}`,
    ADMIN_COLLECT: `${API_BASE_URL}/admin/hot/collect`,
    ADMIN_COLLECT_MODELS: `${API_BASE_URL}/admin/hot/collect-models`,
    ADMIN_STATUS: `${API_BASE_URL}/admin/hot/status`,
    SUMMARY_SETTINGS: `${API_BASE_URL}/admin/hot/settings/summary`,
    SUMMARY_TEST: `${API_BASE_URL}/admin/hot/settings/summary/test`
  },
  OAUTH: {
    AUTHORIZE: (provider: string) => `${API_BASE_URL}/oauth/${provider}/authorize`,
  },
  USER: {
    PERSONINFOS: `${API_BASE_URL}/personInfos`,
    SET_AVATAR: `${API_BASE_URL}/admin/setAvatar`,
    SEND_CAPTCHA: `${API_BASE_URL}/user/sendCaptcha`,
    FORGET_PASSWORD: `${API_BASE_URL}/user/resetPassword`,
    RESET_PASSWORD: `${API_BASE_URL}/admin/user/resetPassword`,
    UPDATE_USER_INFO: `${API_BASE_URL}/user/current/update`,
    BIND_OAUTH: `${API_BASE_URL}/user/bind/oauth`,
    UNBIND_OAUTH: `${API_BASE_URL}/user/unbind/oauth`,
  },
  ADMIN: {
    USERS: `${API_BASE_URL}/admin/users`,
    PERSONINFOS: `${API_BASE_URL}/admin/personInfos`,
    PERSONINFO: `${API_BASE_URL}/admin/personInfo`,
    GETBLOGCOUNT: `${API_BASE_URL}/admin/getBlogCount`,
    GET_VISIT_COUNT_BY_MONTH: `${API_BASE_URL}/admin/getVisitCountByMonth`,
    GETVIEWCOUNT: `${API_BASE_URL}/admin/getViewCount`,
    GETAPPRECIATECOUNT: `${API_BASE_URL}/admin/getAppreciateCount`,
    GETCOMMENTCOUNT: `${API_BASE_URL}/admin/getCommentCount`,
    GETBLOGLIKES: `${API_BASE_URL}/admin/getBlogLikes`,
    BLOG_RECOMMEND: `${API_BASE_URL}/admin/blogs/recommend`,
    ESSAY_RECOMMEND: `${API_BASE_URL}/admin/essays/recommend`,
    ESSAY_PUBLISHED: `${API_BASE_URL}/admin/essays/published`,
    PROJECT_RECOMMEND: `${API_BASE_URL}/admin/projects/recommend`,
    PROJECT_PUBLISHED: `${API_BASE_URL}/admin/projects/published`,
    FRIENDLINK_RECOMMEND: `${API_BASE_URL}/admin/friendLinks/recommend`,
    FRIENDLINK_PUBLISHED: `${API_BASE_URL}/admin/friendLinks/published`,
    FRIENDLINK_PARSE: `${API_BASE_URL}/admin/friendLinks/parse`,
    LIKES_BY_MONTH: `${API_BASE_URL}/admin/getLikesByMonth`,
    VIEWS_BY_MONTH: `${API_BASE_URL}/admin/getViewCountByMonth`,
    BLOGS_BY_MONTH: `${API_BASE_URL}/admin/getBlogCountByMonth`,
    APPRECIATES_BY_MONTH: `${API_BASE_URL}/admin/getAppreciateCountByMonth`,
    COMMENTS_BY_MONTH: `${API_BASE_URL}/admin/getCommentCountByMonth`,
    FULL_TAG_LIST: `${API_BASE_URL}/admin/getFullTagList`,
    GET_FULL_TAG_LIST_AND_BLOG_NUMBER: `${API_BASE_URL}/admin/getFullTagListAndBlogNumber`,
    FULL_TYPE_LIST: `${API_BASE_URL}/admin/getFullTypeList`,
    USER_AREA_LIST: `${API_BASE_URL}/admin/getUserAreaList`,
    COMMMENT_LIST: `${API_BASE_URL}/admin/getCommentList`,
    DOCS: `${API_BASE_URL}/admin/docs`,
    DOC: `${API_BASE_URL}/admin/doc`,
    DOC_RECOMMEND: `${API_BASE_URL}/admin/docs/recommend`,
    DOC_PUBLISHED: `${API_BASE_URL}/admin/docs/published`,
    BLOG_LIST: `${API_BASE_URL}/admin/getBlogList`,
    BLOGS: `${API_BASE_URL}/admin/blogs`,
    USER: `${API_BASE_URL}/admin/user`,
    TAGS: `${API_BASE_URL}/admin/tags`,
    TYPES: `${API_BASE_URL}/admin/types`,
    PROJECT: `${API_BASE_URL}/admin/project`,
    PROJECTS: `${API_BASE_URL}/admin/projects`,
    GITHUB_STARS: `${API_BASE_URL}/admin/github/stars`,
    GITHUB_STAR_TAGS: (repoId: number) => `${API_BASE_URL}/admin/github/stars/${repoId}/tags`,
    GITHUB_STAR_PINNED: (repoId: number) => `${API_BASE_URL}/admin/github/stars/${repoId}/pinned`,
    GITHUB_COLLECT: `${API_BASE_URL}/admin/github/collect`,
    GITHUB_STATUS: `${API_BASE_URL}/admin/github/status`,
    FRIENDLINK: `${API_BASE_URL}/admin/friendLink`,
    FRIENDLINKS: `${API_BASE_URL}/admin/friendLinks`,
    ESSAY: `${API_BASE_URL}/admin/essay`,
    ESSAYS: `${API_BASE_URL}/admin/essays`,
    DEAL_DELETED_TAG: `${API_BASE_URL}/admin/dealDeletedTag`,
    MCP_KEYS: `${API_BASE_URL}/admin/mcp-keys`,
    SITE_CONFIG: `${API_BASE_URL}/admin/site-config`,
    VISITOR_AREA_LIST: `${API_BASE_URL}/admin/visitor/area-list`,
    VISITOR_OVERVIEW: `${API_BASE_URL}/admin/visitor/overview`,
    VISITOR_IP_LIST: `${API_BASE_URL}/admin/visitor/ip-list`,
    VISITOR_CLEAR: `${API_BASE_URL}/admin/visitor/clear`
  }
}

// ==================== 全局搜索 ====================
export type SearchContentType = 'BLOG' | 'ESSAY' | 'PROJECT' | 'DOC'

export interface SearchResultItem {
  id: number
  title: string
  description?: string
  contentType: SearchContentType
  /** 站内相对路径（/blog/1）或项目外链 */
  url: string
  external?: boolean
  score?: number
  updateTime?: string
  /** 服务端 Jsoup 去 HTML 后的纯文本摘要 */
  snippet?: string
}

/** 构造 `/search` 请求地址；type 省略即「全部」 */
export function buildSearchUrl(query: string, type?: SearchContentType, limit = 50): string {
  const params = new URLSearchParams()
  params.set('query', query)
  if (type) params.set('type', type)
  params.set('limit', String(limit))
  return `${ENDPOINTS.SEARCH}?${params.toString()}`
}

/** 后端统一响应结构（`Result<T>`） */
export interface ApiResult<T> {
  flag: boolean
  code: number
  message: string
  data: T
}

// ==================== 站内通知 ====================

export type NotificationType = 'BLOG_COMMENT' | 'ESSAY_COMMENT'
/** 通知指向的内容类型（随笔在新评论区里是 ESSAY） */
export type NotificationTargetType = 'BLOG' | 'ESSAY'

export interface NotificationItem {
  id: number
  /** 通知类型；后端将来新增类型时仍按字符串兼容 */
  type: NotificationType | (string & {})
  actorId?: number | null
  actorName?: string | null
  actorAvatar?: string | null
  targetType: NotificationTargetType | (string & {})
  targetId: number
  parentId?: number | null
  /** 服务端 Jsoup 去 HTML 后的纯文本摘要 */
  excerpt?: string | null
  /** 站内跳转地址：博客 /blog/{id}/，随笔 /essays/#{id} */
  url?: string | null
  read: boolean
  /** epoch 毫秒（Jackson 默认）或 ISO / 时间字符串 */
  createTime: number | string
}

export interface NotificationPage {
  items: NotificationItem[]
  page: number
  size: number
  total: number
  unread: number
}

/** 通知跳转地址：优先用服务端 url，旧数据缺失时按 targetType 拼接 */
export function notificationUrl(
  item: Pick<NotificationItem, 'url' | 'targetType' | 'targetId'>
): string {
  if (item.url) return item.url
  return item.targetType === 'ESSAY' ? `/essays/#${item.targetId}` : `/blog/${item.targetId}/`
}

// ==================== 收藏 ====================

export type BookmarkType = 'BLOG' | 'ESSAY' | 'DOC'

export interface BookmarkItem {
  type: BookmarkType
  /** BLOG / ESSAY 为数值 ID 字符串，DOC 为 docId */
  key: string
  title: string
  subtitle?: string | null
  cover?: string | null
  /** 站内跳转地址，服务端已拼好 */
  url: string
  /** epoch 毫秒或时间字符串 */
  createdAt: number | string
}
