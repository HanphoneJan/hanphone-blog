'use client'

import { useState, useEffect, type CSSProperties, type ReactNode } from 'react'
import dynamic from 'next/dynamic'
import { ENDPOINTS } from '@/lib/api'
import { BarChart3, FileText, ThumbsUp, MessageSquare, Eye, MapPin, Globe2, List, Trash2 } from 'lucide-react'
import { API_CODE } from '@/lib/constants'
import apiClient from '@/lib/utils' // 导入axios实例
import ConfirmDialog from '@/components/shared/ConfirmDialog'
import { SkeletonBlock, SkeletonGroup } from '@/components/shared/Skeleton'
import { SkeletonScope, SkeletonSlot } from '@/components/shared/SkeletonMode'
import { alertSuccess } from '@/lib/Alert'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

// 图表组件懒加载（echarts 体积大，避免进首屏）
const BlogChart = dynamic(() => import('@/components/charts/BlogChart').then((m) => m.default), { ssr: false })
const TagChart = dynamic(() => import('@/components/charts/TagChart').then((m) => m.default), { ssr: false })
const TypeChart = dynamic(() => import('@/components/charts/TypeChart').then((m) => m.default), { ssr: false })
const VisitorMap = dynamic(() => import('@/components/charts/VisitorMap').then((m) => m.default), { ssr: false })
const VisitorWorldMap = dynamic(() => import('@/components/charts/VisitorWorldMap').then((m) => m.default), { ssr: false })

// 定义类型
interface StatData {
  title: string
  value: number
  icon: ReactNode
}

const CHART_BAR_HEIGHTS = [
  'h-[42%]',
  'h-[66%]',
  'h-[54%]',
  'h-[82%]',
  'h-[72%]',
  'h-[90%]',
  'h-[60%]',
  'h-[76%]',
  'h-[48%]',
  'h-[68%]',
  'h-[86%]',
  'h-[58%]',
]

function ChartBarSkeleton() {
  return (
    <SkeletonGroup className="flex h-full w-full flex-col gap-3" label="正在加载网站数据统计">
      <div className="flex flex-wrap items-center gap-3">
        {[0, 1, 2, 3].map((key) => (
          <SkeletonBlock key={key} className="h-3 w-14" />
        ))}
      </div>
      <div className="flex min-h-0 flex-1 items-end gap-1.5 sm:gap-3">
        {CHART_BAR_HEIGHTS.map((height, index) => (
          <SkeletonBlock key={index} className={`flex-1 rounded-t ${height}`} />
        ))}
      </div>
    </SkeletonGroup>
  )
}

function ChartPieSkeleton() {
  return (
    <SkeletonGroup
      className="flex h-full w-full items-center justify-center gap-4 sm:gap-6"
      label="正在加载分布图表"
    >
      <SkeletonBlock className="h-28 w-28 shrink-0 rounded-full sm:h-32 sm:w-32 lg:h-40 lg:w-40" />
      <div className="space-y-3">
        {[0, 1, 2].map((key) => (
          <div key={key} className="flex items-center gap-2">
            <SkeletonBlock className="h-2.5 w-2.5 rounded-full" />
            <SkeletonBlock className="h-3 w-16 sm:w-20" />
          </div>
        ))}
      </div>
    </SkeletonGroup>
  )
}

function ChartMapSkeleton() {
  return (
    <SkeletonGroup className="relative h-full w-full" label="正在加载访客分布地图">
      <SkeletonBlock className="absolute left-[8%] top-[18%] h-[30%] w-[24%] rounded-[45%]" />
      <SkeletonBlock className="absolute left-[28%] top-[30%] h-[26%] w-[18%] rounded-[45%]" />
      <SkeletonBlock className="absolute left-[44%] top-[14%] h-[32%] w-[30%] rounded-[45%]" />
      <SkeletonBlock className="absolute left-[64%] top-[38%] h-[24%] w-[18%] rounded-[45%]" />
      <SkeletonBlock className="absolute left-[18%] top-[58%] h-[20%] w-[20%] rounded-[45%]" />
      <SkeletonBlock className="absolute left-[60%] top-[62%] h-[18%] w-[16%] rounded-[45%]" />
    </SkeletonGroup>
  )
}

interface ChartCardProps {
  title: string
  icon: ReactNode
  titleClassName?: string
  headerClassName?: string
  headerRight?: ReactNode
  aboveChart?: ReactNode
  afterChart?: ReactNode
  className?: string
  showSkeleton: boolean
  ready: boolean
  skeleton: ReactNode
  heightStyle: CSSProperties
  children: ReactNode
}

/** 图表卡片外壳：真实图表与骨架共用同一容器和标题栏，骨架只替换内容区 */
function ChartCard({
  title,
  icon,
  titleClassName = 'text-base sm:text-lg',
  headerClassName = 'flex items-center mb-4 sm:mb-6',
  headerRight,
  aboveChart,
  afterChart,
  className = '',
  showSkeleton,
  ready,
  skeleton,
  heightStyle,
  children,
}: ChartCardProps) {
  return (
    <div
      className={`bg-[rgb(var(--card))] backdrop-blur-sm rounded-xl shadow-sm border border-[rgb(var(--border))] p-4 sm:p-6 transition-all duration-150 hover:shadow-lg ${className}`}
    >
      <div className={headerClassName}>
        <div className="flex items-center">
          {icon}
          <h2 className={`font-semibold text-[rgb(var(--primary))] ${titleClassName}`}>{title}</h2>
        </div>
        {headerRight}
      </div>
      {aboveChart}
      <div className="w-full overflow-hidden" style={heightStyle}>
        {showSkeleton ? skeleton : ready ? children : null}
      </div>
      {afterChart}
    </div>
  )
}

export default function DashboardPage() {
  // 状态管理 - 默认选中访问量卡片（索引0）
  const [stats, setStats] = useState<StatData[]>([
    { title: '总访问量', value: 0, icon: <Eye className="h-5 w-5 text-[rgb(var(--primary))]" /> },
    { title: '博客总数', value: 0, icon: <FileText className="h-5 w-5 text-[rgb(var(--primary))]" /> },
    { title: '点赞数', value: 0, icon: <ThumbsUp className="h-5 w-5 text-[rgb(var(--primary))]" /> },
    { title: '评论数', value: 0, icon: <MessageSquare className="h-5 w-5 text-[rgb(var(--primary))]" /> }
  ])
  const [selectedCard, setSelectedCard] = useState(0) // 默认选中访问量卡片
  const [loading, setLoading] = useState(true)
  const [screenWidth, setScreenWidth] = useState<number | null>(null) // 初始为null，表示未获取到实际宽度
  const [visitorOverview, setVisitorOverview] = useState<any>(null)
  const [visitorIpList, setVisitorIpList] = useState<any[]>([])
  const [visitorPageSize] = useState(20)
  const [visitorPage, setVisitorPage] = useState(1)
  const [visitorTotal, setVisitorTotal] = useState(0)
  const [visitorKeyword, setVisitorKeyword] = useState('')
  const [visitorSortBy, setVisitorSortBy] = useState('lastVisitTime')
  const [visitorOrder, setVisitorOrder] = useState<'asc' | 'desc'>('desc')
  const [visitorRefreshKey, setVisitorRefreshKey] = useState(0)
  const [visitorClearConfirm, setVisitorClearConfirm] = useState(false)
  const forceSkeleton = useSkeletonPreview()
  const showSkeleton = forceSkeleton || loading

  // 检测客户端环境并设置初始屏幕宽度
  useEffect(() => {
    // 仅在客户端设置屏幕宽度
    setScreenWidth(window.innerWidth)

    const handleResize = () => {
      setScreenWidth(window.innerWidth)
    }

    window.addEventListener('resize', handleResize)
    
    return () => {
      window.removeEventListener('resize', handleResize)
    }
  }, [])

  // API调用函数
  const fetchData = async (url: string, method: string = 'GET', data?: unknown) => {
    try {
      setLoading(true)
      const response = await apiClient({
        url,
        method,
        data: method !== 'GET' ? data : undefined,
        params: method === 'GET' ? data : undefined
      })

      setLoading(false)
      return response.data
    } catch (error) {
      console.log(`Error fetching ${url}:`, error)
      setLoading(false)
      return { code: 500, data: 0 }
    }
  }

  // 获取统计数据
  const getCountList = async () => {
    try {
      setLoading(true)

      // 并行请求所有统计数据
      const [blogRes, viewRes, appreciateRes, commentRes] = await Promise.all([
        fetchData(ENDPOINTS.ADMIN.GETBLOGCOUNT),
        fetchData(ENDPOINTS.GET_VISIT_COUNT),
        fetchData(ENDPOINTS.ADMIN.GETBLOGLIKES),
        fetchData(ENDPOINTS.ADMIN.GETCOMMENTCOUNT)
      ])

      setStats([
        {
          title: '总访问量',
          value: viewRes.code === API_CODE.SUCCESS ? viewRes.data : 0,
          icon: <Eye className="h-5 w-5 text-[rgb(var(--primary))]" />
        },
        {
          title: '博客总数',
          value: blogRes.code === API_CODE.SUCCESS ? blogRes.data : 0,
          icon: <FileText className="h-5 w-5 text-[rgb(var(--primary))]" />
        },
        {
          title: '点赞数',
          value: appreciateRes.code === API_CODE.SUCCESS ? appreciateRes.data : 0,
          icon: <ThumbsUp className="h-5 w-5 text-[rgb(var(--primary))]" />
        },
        {
          title: '评论数',
          value: commentRes.code === API_CODE.SUCCESS ? commentRes.data : 0,
          icon: <MessageSquare className="h-5 w-5 text-[rgb(var(--primary))]" />
        }
      ])
    } catch (error) {
      console.log('Failed to fetch statistics:', error)
    } finally {
      setLoading(false)
    }
  }

  // 组件挂载时获取数据
  useEffect(() => {
    getCountList()
  }, [])

  const fetchVisitorOverview = async () => {
    try {
      const res = await apiClient.get(ENDPOINTS.ADMIN.VISITOR_OVERVIEW)
      if (res.data?.code === API_CODE.SUCCESS) setVisitorOverview(res.data.data)
    } catch { /* ignore */ }
  }

  const fetchVisitorIpList = async () => {
    try {
      const params: Record<string, any> = {
        page: visitorPage,
        pageSize: visitorPageSize,
        sortBy: visitorSortBy,
        order: visitorOrder
      }
      if (visitorKeyword.trim()) params.keyword = visitorKeyword.trim()
      const res = await apiClient.get(ENDPOINTS.ADMIN.VISITOR_IP_LIST, { params })
      if (res.data?.code === API_CODE.SUCCESS) {
        setVisitorIpList(res.data.data?.content ?? [])
        setVisitorTotal(res.data.data?.totalElements ?? 0)
      }
    } catch { /* ignore */ }
  }

  const resetVisitorPage = () => setVisitorPage(1)

  // 筛选/排序/分页状态变化时重新请求 IP 明细
  useEffect(() => {
    fetchVisitorIpList()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [visitorPage, visitorKeyword, visitorSortBy, visitorOrder, visitorRefreshKey])

  const handleVisitorClear = async () => {
    try {
      await apiClient.post(ENDPOINTS.ADMIN.VISITOR_CLEAR)
      alertSuccess('访客 IP 数据已清理')
      fetchVisitorOverview()
      // 触发 IP 明细与世界地图重新拉取（清理后应反映为空）
      resetVisitorPage()
      setVisitorRefreshKey((k) => k + 1)
    } catch { /* ignore */ }
    setVisitorClearConfirm(false)
  }

  // 客户端就绪后拉取访客概览
  useEffect(() => {
    if (screenWidth !== null) {
      fetchVisitorOverview()
    }
  }, [screenWidth])

  // 选择卡片的处理函数
  const selectCard = (id: number) => {
    setSelectedCard(id)
    console.log(id)
  }

  // 根据屏幕宽度确定图表高度
  const getChartHeight = () => {
    if (!screenWidth) return 350 // 默认高度，直到获取到实际屏幕宽度
    if (screenWidth < 640) return 250
    if (screenWidth < 1024) return 300
    return 350
  }

  // 小图表高度
  const getSmallChartHeight = () => {
    if (!screenWidth) return 300 // 默认高度，直到获取到实际屏幕宽度
    if (screenWidth < 640) return 200
    if (screenWidth < 1024) return 250
    return 300
  }

  // 骨架占位尺寸
  const currentWidth = screenWidth || 1200
  const titleWidth = currentWidth < 640 ? 'w-20' : 'w-24'
  const valueWidth = currentWidth < 640 ? 'w-28' : 'w-32'
  const valueHeight = currentWidth < 640 ? 'h-7' : 'h-8'

  // 图表容器高度，避免布局抖动
  const chartContainerStyle = {
    height: getChartHeight(),
    minHeight: getChartHeight()
  }

  const smallChartContainerStyle = {
    height: getSmallChartHeight(),
    minHeight: getSmallChartHeight()
  }

  return (
    <div
      className="font-sans min-h-screen flex flex-col bg-[rgb(var(--bg))] text-[rgb(var(--text))] relative overflow-hidden"
      style={{ background: 'linear-gradient(to bottom, rgb(var(--bg)))' }}
    >
      {/* 背景装饰 - 已移除，保持纯白背景 */}

      <main className="flex-1 w-full max-w-7xl mx-auto px-2 py-2 relative z-10">
        {/* 顶部统计卡片 - 响应式网格布局 */}
        <SkeletonScope active={showSkeleton}>
          <div
            className="grid grid-cols-2 lg:grid-cols-4 gap-4 md:gap-6 mb-4 md:mb-6"
            role={showSkeleton ? 'status' : undefined}
            aria-busy={showSkeleton || undefined}
            aria-label={showSkeleton ? '正在加载站点统计' : undefined}
          >
            {stats.map((item, index) => {
              return (
                <div
                  key={index}
                  onClick={() => selectCard(index)}
                  className={`bg-[rgb(var(--card))] backdrop-blur-sm rounded-xl shadow-sm border border-[rgb(var(--border))] p-4 sm:p-5 md:p-6 cursor-pointer transition-all duration-150 hover:shadow-lg hover:border-[rgb(var(--primary))]/30 ${
                    showSkeleton
                      ? index === selectedCard
                        ? 'ring-2 ring-[rgb(var(--primary))] border-[rgb(var(--primary))]/30'
                        : 'hover:border-[rgb(var(--border))]'
                      : selectedCard === index
                      ? 'ring-2 ring-[rgb(var(--primary))]'
                      : 'hover:border-[rgb(var(--border))]'
                  }`}
                  style={{ minHeight: (screenWidth || 1200) < 640 ? '120px' : '140px' }}
                >
                  <div className="h-full flex flex-col justify-between">
                    <div>
                      <SkeletonSlot fallback={<SkeletonBlock className="h-5 w-5" />}>
                        {() => item.icon}
                      </SkeletonSlot>
                    </div>
                    <div className="mt-2">
                      <SkeletonSlot
                        fallback={<SkeletonBlock className={`h-4 sm:h-5 ${titleWidth}`} />}
                      >
                        {() => (
                          <p className="text-[rgb(var(--text))] text-sm sm:text-base">{item.title}</p>
                        )}
                      </SkeletonSlot>
                      <SkeletonSlot
                        fallback={
                          <SkeletonBlock className={`mt-1 sm:mt-2 ${valueHeight} ${valueWidth}`} />
                        }
                      >
                        {() => (
                          <h2 className="text-2xl sm:text-3xl font-bold mt-1 sm:mt-2 text-[rgb(var(--primary))]">
                            {item.value.toLocaleString()}
                          </h2>
                        )}
                      </SkeletonSlot>
                    </div>
                  </div>
                </div>
              )
            })}
          </div>
        </SkeletonScope>

        {/* 主要图表区域 */}
        <ChartCard
          title="网站数据统计"
          icon={<BarChart3 className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />}
          titleClassName="text-lg sm:text-xl"
          className="mb-4 md:mb-6"
          showSkeleton={showSkeleton}
          ready={screenWidth !== null}
          skeleton={<ChartBarSkeleton />}
          heightStyle={chartContainerStyle}
        >
          <BlogChart psMsg={selectedCard} style={{ width: '100%', height: '100%' }} />
        </ChartCard>

        {/* 三个小图表区域 - 响应式布局 */}
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4 md:gap-6 mb-6 md:mb-10">
          <ChartCard
            title="标签分布"
            icon={<FileText className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />}
            showSkeleton={showSkeleton}
            ready={screenWidth !== null}
            skeleton={<ChartPieSkeleton />}
            heightStyle={smallChartContainerStyle}
          >
            <TagChart style={{ width: '100%', height: '100%' }} />
          </ChartCard>

          <ChartCard
            title="类型分布"
            icon={<FileText className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />}
            showSkeleton={showSkeleton}
            ready={screenWidth !== null}
            skeleton={<ChartPieSkeleton />}
            heightStyle={smallChartContainerStyle}
          >
            <TypeChart style={{ width: '100%', height: '100%' }} />
          </ChartCard>

          <ChartCard
            title="访问者分布"
            icon={<MapPin className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />}
            showSkeleton={showSkeleton}
            ready={screenWidth !== null}
            skeleton={<ChartMapSkeleton />}
            heightStyle={smallChartContainerStyle}
          >
            <VisitorMap style={{ width: '100%', height: '100%' }} />
          </ChartCard>
        </div>

        {/* 访客 IP 分布（全球）卡片 - 独立整行全宽 */}
        <ChartCard
          title="访客 IP 分布（全球）"
          icon={<Globe2 className="h-5 w-5 mr-2 text-[rgb(var(--primary))]" />}
          headerClassName="flex flex-wrap items-center justify-between gap-3 mb-4 sm:mb-6"
          headerRight={
            <button
              onClick={() => setVisitorClearConfirm(true)}
              className="inline-flex items-center gap-1 text-xs px-3 py-1.5 rounded-lg border border-[rgb(var(--border))] text-[rgb(var(--muted-foreground))] hover:text-red-500 hover:border-red-400 transition-colors"
            >
              <Trash2 className="h-3.5 w-3.5" /> 清理数据
            </button>
          }
          aboveChart={
            visitorOverview ? (
              <div className="flex flex-wrap gap-4 mb-3 text-sm">
                <span className="text-[rgb(var(--muted-foreground))]">访客IP(UV): <b className="text-[rgb(var(--primary))]">{visitorOverview.uv}</b></span>
                <span className="text-[rgb(var(--muted-foreground))]">访问次数(PV): <b className="text-[rgb(var(--primary))]">{visitorOverview.pv}</b></span>
                <span className="text-[rgb(var(--muted-foreground))]">未知区域: <b className="text-[rgb(var(--primary))]">{visitorOverview.unknownRegion}</b> ({visitorOverview.unknownRegionPercent}%)</span>
              </div>
            ) : null
          }
          className="mb-6 md:mb-10"
          showSkeleton={showSkeleton}
          ready={screenWidth !== null}
          skeleton={<ChartMapSkeleton />}
          heightStyle={chartContainerStyle}
          afterChart={
            /* IP 明细：筛选 + 排序 + 分页 */
            <div className="mt-6">
              <div className="flex flex-wrap items-center gap-3 mb-3">
                <div className="flex items-center gap-2">
                  <List className="h-4 w-4 text-[rgb(var(--primary))]" />
                  <h3 className="text-sm font-semibold text-[rgb(var(--primary))]">IP 明细（共 {visitorTotal} 条）</h3>
                </div>
                <div className="flex-1 min-w-[160px]">
                  <input
                    value={visitorKeyword}
                    onChange={(e) => { setVisitorKeyword(e.target.value); resetVisitorPage() }}
                    placeholder="搜索国家/省份/城市/IP…"
                    className="w-full text-xs px-3 py-1.5 rounded-lg border border-[rgb(var(--border))] bg-transparent text-[rgb(var(--text))] placeholder:text-[rgb(var(--muted-foreground))] focus:outline-none focus:border-[rgb(var(--primary))]"
                  />
                </div>
                <select
                  value={visitorSortBy}
                  onChange={(e) => { setVisitorSortBy(e.target.value); resetVisitorPage() }}
                  className="text-xs px-3 py-1.5 rounded-lg border border-[rgb(var(--border))] bg-transparent text-[rgb(var(--text))] focus:outline-none focus:border-[rgb(var(--primary))]"
                >
                  <option value="lastVisitTime">按最近访问</option>
                  <option value="visitCount">按访问次数</option>
                </select>
                <button
                  onClick={() => { setVisitorOrder((o) => (o === 'asc' ? 'desc' : 'asc')); resetVisitorPage() }}
                  className="inline-flex items-center gap-1 text-xs px-3 py-1.5 rounded-lg border border-[rgb(var(--border))] text-[rgb(var(--muted-foreground))] hover:text-[rgb(var(--primary))] hover:border-[rgb(var(--primary))] transition-colors"
                >
                  {visitorOrder === 'asc' ? '升序 ↑' : '降序 ↓'}
                </button>
              </div>

              {visitorIpList.length > 0 ? (
                <>
                  <div className="max-h-96 overflow-auto">
                    <table className="w-full text-xs text-[rgb(var(--muted-foreground))]">
                      <thead>
                        <tr className="border-b border-[rgb(var(--border))] text-left">
                          <th className="py-1 pr-2">IP</th><th className="py-1 pr-2">国家</th><th className="py-1 pr-2">省份</th>
                          <th className="py-1 pr-2">城市</th><th className="py-1 pr-2">次数</th><th className="py-1">最近访问</th>
                        </tr>
                      </thead>
                      <tbody>
                        {visitorIpList.map((v: any) => (
                          <tr key={v.id} className="border-b border-[rgb(var(--border))]/50">
                            <td className="py-1 pr-2 font-mono">{v.ip}</td>
                            <td className="py-1 pr-2">{v.country ?? '-'}</td>
                            <td className="py-1 pr-2">{v.province ?? '-'}</td>
                            <td className="py-1 pr-2">{v.city ?? '-'}</td>
                            <td className="py-1 pr-2">{v.visitCount}</td>
                            <td className="py-1">{v.lastVisitTime ? new Date(v.lastVisitTime).toLocaleString() : '-'}</td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                  <div className="flex items-center justify-between mt-3 text-xs text-[rgb(var(--muted-foreground))]">
                    <span>第 {visitorPage} 页</span>
                    <div className="flex items-center gap-2">
                      <button
                        onClick={() => setVisitorPage((p) => Math.max(1, p - 1))}
                        disabled={visitorPage <= 1}
                        className="px-3 py-1 rounded-lg border border-[rgb(var(--border))] disabled:opacity-40 hover:text-[rgb(var(--primary))] hover:border-[rgb(var(--primary))] transition-colors"
                      >
                        上一页
                      </button>
                      <button
                        onClick={() => setVisitorPage((p) => p + 1)}
                        disabled={visitorPage * visitorPageSize >= visitorTotal}
                        className="px-3 py-1 rounded-lg border border-[rgb(var(--border))] disabled:opacity-40 hover:text-[rgb(var(--primary))] hover:border-[rgb(var(--primary))] transition-colors"
                      >
                        下一页
                      </button>
                    </div>
                  </div>
                </>
              ) : (
                <p className="text-xs text-[rgb(var(--muted-foreground))] py-4 text-center">暂无访客 IP 数据</p>
              )}
            </div>
          }
        >
          <VisitorWorldMap style={{ width: '100%', height: '100%' }} refreshKey={visitorRefreshKey} />
        </ChartCard>

        {/* 清理访客数据确认对话框 */}
        <ConfirmDialog
          isOpen={visitorClearConfirm}
          title="确认清理"
          message="确定清理全部访客 IP 数据？此操作不可撤销。"
          confirmText="确认清理"
          cancelText="取消"
          variant="danger"
          onConfirm={handleVisitorClear}
          onCancel={() => setVisitorClearConfirm(false)}
        />
      </main>
    </div>
  )
}