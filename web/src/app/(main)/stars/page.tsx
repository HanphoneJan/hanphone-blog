import { API_CODE } from '@/lib/constants'
import { SERVER_API_BASE } from '@/lib/config'
import StarsClient, { type GithubStarsResponse } from './StarsClient'

// ISR：采集每日更新，页面最多 5 分钟缓存，避免构建期快照
export const revalidate = 300

const API = SERVER_API_BASE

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
