import { API_CODE } from '@/lib/constants'
import StarsClient, { type GithubStarsResponse } from './StarsClient'

// ISR：采集每日更新，页面最多 5 分钟缓存，避免构建期快照
export const revalidate = 300

// 服务端渲染优先走内网后端（直连 8090，注意无 /api 前缀，nginx 才加 /api）；否则回落到公网
const RAW_INTERNAL = process.env.API_INTERNAL_BASE_URL
const API =
  RAW_INTERNAL && RAW_INTERNAL.trim()
    ? RAW_INTERNAL.trim().replace(/\/api\/?$/, '')
    : process.env.NEXT_PUBLIC_API_BASE_URL || 'http://localhost:8090/api'

const EMPTY: GithubStarsResponse = {
  lastUpdated: null,
  count: 0,
  repositories: [],
  tags: {},
  pinned: [],
}

async function fetchStars(): Promise<GithubStarsResponse> {
  try {
    const res = await fetch(`${API}/stars`, { next: { revalidate: 300 } })
    if (!res.ok) {
      throw new Error(`HTTP error! status: ${res.status}`)
    }
    const json = await res.json()
    if (json.code === API_CODE.SUCCESS && json.data) {
      const d = json.data
      return {
        lastUpdated: d.lastUpdated ?? null,
        count: typeof d.count === 'number' ? d.count : 0,
        repositories: Array.isArray(d.repositories) ? d.repositories : [],
        tags: d.tags && typeof d.tags === 'object' ? d.tags : {},
        pinned: Array.isArray(d.pinned) ? d.pinned : [],
      }
    }
    return EMPTY
  } catch (error) {
    console.error('Failed to fetch GitHub stars:', error)
    return EMPTY
  }
}

export default async function StarsPage() {
  const data = await fetchStars()
  return <StarsClient data={data} />
}
