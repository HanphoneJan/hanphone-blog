'use client'
import { useState, useEffect, useRef, useMemo, useCallback } from 'react'
import { createPortal } from 'react-dom'
import { useRouter, usePathname } from 'next/navigation'
import Link, { useLinkStatus } from 'next/link'
import Image from 'next/image'
import {
  ChevronDown,
  Heart,
  Loader2,
  Menu,
  Moon,
  PanelLeftClose,
  PanelLeftOpen,
  Sun,
  X,
  Zap
} from 'lucide-react'
import { useUser } from '@/contexts/UserContext'
import { useTheme } from '@/contexts/ThemeProvider'
import { useSiteConfig } from '@/contexts/SiteConfigContext'
import { ROUTES, ASSETS, HOME_CONFIG, TIME, Z_INDEX } from '@/lib/constants'
import {
  ADMIN_NAV_GROUPS,
  findActiveAdminGroupKey,
  isAdminNavItemActive,
  type AdminNavGroupKey
} from '@/lib/adminNavigation'

interface AdminHeaderProps {
  children?: React.ReactNode
}

interface NavItemInnerProps {
  active: boolean
  icon: React.ReactNode
  label: string
  isCollapse: boolean
  isMobileView: boolean
  onPending: (pending: boolean) => void
}

/**
 * 导航项内部渲染：用 useLinkStatus 感知「本次导航是否进行中」，
 * 进行中时在图标处显示转圈，并向父级汇报以驱动顶部进度条。
 * 注意：useLinkStatus 必须在 <Link> 的子组件中调用。
 */
function NavItemInner({ active, icon, label, isCollapse, isMobileView, onPending }: NavItemInnerProps) {
  const { pending } = useLinkStatus()

  useEffect(() => {
    if (!pending) return
    onPending(true)
    return () => onPending(false)
  }, [pending, onPending])

  return (
    <>
      <span
        className={`inline-flex shrink-0 items-center justify-center transition-colors group-hover:text-[rgb(var(--primary))] ${
          active ? 'text-[rgb(var(--primary))]' : 'text-[rgb(var(--primary)/0.8)]'
        }`}
      >
        {pending ? <Loader2 size={18} className="animate-spin" /> : icon}
      </span>
      {(!isCollapse || isMobileView) && (
        <span className="truncate">{label}</span>
      )}
    </>
  )
}

interface ThemeToggleButtonProps {
  theme: string
  animate: boolean
  onToggle: () => void
}

/** 主题切换按钮提到组件外部，避免 AdminHeader 每次渲染都重挂载导致焦点丢失 */
const ThemeToggleButton: React.FC<ThemeToggleButtonProps> = ({ theme, animate, onToggle }) => {
  const getThemeIcon = () => {
    switch (theme) {
      case 'light':
        return <Sun className="h-5 w-5 text-yellow-500" />
      case 'dark':
        return <Moon className="h-5 w-5 text-blue-300" />
      case 'macaron':
        return <Heart className="h-5 w-5 text-pink-400" />
      case 'cyber':
        return <Zap className="h-5 w-5 text-cyan-400" />
      default:
        return <Sun className="h-5 w-5 text-yellow-500" />
    }
  }

  const getThemeLabel = () => {
    switch (theme) {
      case 'light':
        return '当前：浅色模式'
      case 'dark':
        return '当前：深色模式'
      case 'macaron':
        return '当前：马卡龙主题'
      case 'cyber':
        return '当前：赛博朋克主题'
      default:
        return '切换主题'
    }
  }

  return (
    <div className="relative">
      <button
        type="button"
        onClick={onToggle}
        className="relative z-10 p-2 rounded-full bg-[rgb(var(--card))] hover:bg-[rgb(var(--hover))] transition-colors"
        aria-label={getThemeLabel()}
        title={getThemeLabel()}
      >
        {getThemeIcon()}
      </button>
      {/* 放射遮罩必须 pointer-events-none，否则 500ms 动画期间会吞掉全屏点击 */}
      <div
        aria-hidden="true"
        className={`fixed inset-0 rounded-full z-100 pointer-events-none transition-all duration-500 ease-out ${
          animate ? 'opacity-100 scale-200' : 'opacity-0 scale-0'
        }`}
      />
    </div>
  )
}

const AdminHeader: React.FC<AdminHeaderProps> = ({ children }) => {  const router = useRouter()
  const { config: siteConfig } = useSiteConfig()
  const pathname = usePathname() || ''
  const [isCollapse, setIsCollapse] = useState(false)
  const [screenWidth, setScreenWidth] = useState<number>(HOME_CONFIG.INIT_SCREEN_WIDTH)
  const [showUserOptions, setShowUserOptions] = useState(false)
  const [isMobileMenuOpen, setIsMobileMenuOpen] = useState(false)
  // 新增状态管理客户端hydration后的视图判断
  const [isClientHydrated, setIsClientHydrated] = useState(false)
  // 分组默认全部展开；桌面与移动端共用同一份折叠状态
  const [expandedGroups, setExpandedGroups] = useState<Set<AdminNavGroupKey>>(
    () => new Set(ADMIN_NAV_GROUPS.map(group => group.key))
  )
  // 新增：控制主题切换放射动画的状态
  const [animateThemeToggle, setAnimateThemeToggle] = useState(false)

  // 用于计算下拉框位置的ref
  const avatarRef = useRef<HTMLDivElement>(null)
  const maskRef = useRef<HTMLDivElement>(null)
  // 创建一个ref用于portal容器
  const portalRef = useRef<HTMLDivElement | null>(null)

  // 导航进行中计数（可能同时有多个链接处于 pending），驱动顶部进度条
  const navPendingCount = useRef(0)
  const [navPending, setNavPending] = useState(false)
  const handleNavPending = useCallback((pending: boolean) => {
    navPendingCount.current = Math.max(0, navPendingCount.current + (pending ? 1 : -1))
    setNavPending(navPendingCount.current > 0)
  }, [])

  // 路由切换完成后复位，避免个别链接清理未触发导致进度条卡住
  useEffect(() => {
    navPendingCount.current = 0
    setNavPending(false)
  }, [pathname])

  const { userInfo, token, onLogout } = useUser()
  const { theme, toggleTheme } = useTheme()

  // 计算下拉框位置
  const getDropdownPosition = () => {
    if (typeof window === 'undefined' || !avatarRef.current) {
      return { top: 0, left: 0, width: 180 }
    }

    const rect = avatarRef.current.getBoundingClientRect()
    const scrollTop = window.pageYOffset || document.documentElement.scrollTop
    const scrollLeft = window.pageXOffset || document.documentElement.scrollLeft

    return {
      top: rect.bottom + scrollTop,
      left: rect.left + scrollLeft - 140, // 左移调整位置，使下拉框对齐头像右侧
      width: 180 // 固定宽度
    }
  }

  const calculateWidth = () => {
    return isCollapse ? '64px' : '208px'
  }

  const toggleGroup = (key: AdminNavGroupKey) => {
    setExpandedGroups(prev => {
      const next = new Set(prev)
      if (next.has(key)) next.delete(key)
      else next.add(key)
      return next
    })
  }

  const closeMobileMenu = () => {
    if (isMobileView) {
      setIsMobileMenuOpen(false)
    }
  }

  const goToHomePage = () => {
    setShowUserOptions(false)
    closeMobileMenu()
    router.push(ROUTES.HOME)
  }

  // 未登录用户从头像菜单进入登录页，登录后可回到当前后台路径
  const goToLogin = () => {
    setShowUserOptions(false)
    closeMobileMenu()
    router.push('/login?next=' + encodeURIComponent(pathname))
  }

  const screenAdapter = () => {
    const newWidth = window.innerWidth
    setScreenWidth(newWidth)
    // 用 setState 的函数式更新，避免空依赖 effect 里闭包捕获到旧的 isCollapse
    if (newWidth > 768) {
      setIsCollapse(false)
      setIsMobileMenuOpen(false)
    }
  }

  // 切换路由时确保当前分组是展开的；不影响用户手动折叠的其它分组
  useEffect(() => {
    const activeGroup = findActiveAdminGroupKey(pathname)
    if (!activeGroup) return
    setExpandedGroups(prev =>
      prev.has(activeGroup) ? prev : new Set(prev).add(activeGroup)
    )
  }, [pathname])

  // 点击页面其他区域关闭下拉框
  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (avatarRef.current && !avatarRef.current.contains(e.target as Node)) {
        setShowUserOptions(false)
      }
    }

    // 监听滚动事件，关闭下拉框
    const handleScroll = () => {
      setShowUserOptions(false)
    }

    window.addEventListener('click', handleClickOutside)
    window.addEventListener('scroll', handleScroll)

    return () => {
      window.removeEventListener('click', handleClickOutside)
      window.removeEventListener('scroll', handleScroll)
    }
  }, [])

  // 客户端hydration完成后初始化
  useEffect(() => {
    // 标记客户端已完成hydration
    setIsClientHydrated(true)
    // 初始化屏幕宽度
    setScreenWidth(window.innerWidth)
    // 执行屏幕适配
    screenAdapter()
    // 监听窗口大小变化
    window.addEventListener('resize', screenAdapter)

    return () => {
      window.removeEventListener('resize', screenAdapter)
    }
  }, [])

  // 仅在客户端hydration完成后才计算视图类型
  const isMobileView = isClientHydrated && screenWidth <= 768
  const isTabletView = isClientHydrated && screenWidth > 768 && screenWidth <= 1024
  // 桌面端收起成 64px 图标条
  const isIconBar = isCollapse && !isMobileView

  // 获取下拉框位置（仅在下拉框打开时计算，避免每次渲染同步读取布局）
  const dropdownPosition = useMemo(
    () => (showUserOptions ? getDropdownPosition() : { top: 0, left: 0, width: 180 }),
    [showUserOptions]
  )

  // 点击触发：先开启动画，再切换主题，动画结束后重置状态
  const handleThemeToggle = () => {
    setAnimateThemeToggle(true)
    toggleTheme()
    setTimeout(() => setAnimateThemeToggle(false), TIME.LONG_PRESS_DURATION)
  }

  return (
    <div className="flex w-full h-screen h-dvh bg-[rgb(var(--bg))] overflow-hidden">
      {/* 顶部导航进度条：点击导航、路由切换进行中时立即显示 */}
      <div id="global-loading-bar" className={navPending ? 'active' : ''} aria-hidden="true" />
      <aside
        className={`z-50 flex shrink-0 flex-col overflow-hidden border-r border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] backdrop-blur-sm transition-all duration-300 ${
          isMobileView
            ? 'fixed left-0 top-14 z-45 h-[calc(100vh-3.5rem)] transform transition-transform duration-300'
            : ''
        }`}
        style={{
          width: isMobileView ? '240px' : calculateWidth(),
          // 移动端用 dvh 升级固定高度，桌面端由外层 flex 拉伸撑满，无需 minHeight
          height: isMobileView ? 'calc(100dvh - 3.5rem)' : undefined,
          transform: isMobileView
            ? isMobileMenuOpen
              ? 'translateX(0)'
              : 'translateX(-100%)'
            : 'none'
        }}
      >
        {/* 侧栏品牌区 + 桌面收起/展开按钮 */}
        <div
          className={`flex shrink-0 items-center gap-2.5 border-b border-[rgb(var(--border))] py-3 ${
            isIconBar ? 'justify-center px-0' : 'px-3'
          }`}
        >
          {!isIconBar && (
            <>
              <span className="relative h-8 w-8 shrink-0 overflow-hidden rounded-lg border border-[rgb(var(--border))] bg-white">
                <Image
                  src={ASSETS.LOGO}
                  alt={siteConfig.seo.name}
                  fill
                  sizes="32px"
                  className="object-cover"
                />
              </span>
              <div className="min-w-0 flex-1 leading-tight">
                <p className="truncate text-[13px] font-semibold text-[rgb(var(--text))]">{siteConfig.seo.name}</p>
                <p className="truncate text-[11px] text-[rgb(var(--text-muted))]">管理后台</p>
              </div>
            </>
          )}
          {!isMobileView && (
            <button
              type="button"
              onClick={() => setIsCollapse(prev => !prev)}
              aria-label={isCollapse ? '展开侧栏' : '收起侧栏'}
              aria-expanded={!isCollapse}
              title={isCollapse ? '展开侧栏' : '收起侧栏'}
              className="grid h-8 w-8 shrink-0 place-items-center rounded-lg text-[rgb(var(--text-muted))] transition-colors hover:bg-[rgb(var(--hover))] hover:text-[rgb(var(--primary))] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[rgb(var(--primary))]"
            >
              {isCollapse ? <PanelLeftOpen size={18} /> : <PanelLeftClose size={18} />}
            </button>
          )}
        </div>

        <nav
          className={`admin-sidebar-nav ${
            isMobileView
              ? 'h-full w-full overflow-y-auto'
              : 'min-h-0 flex-1 overflow-y-auto overscroll-contain [scrollbar-gutter:stable]'
          }`}
        >
          <div className="py-3">
            {ADMIN_NAV_GROUPS.map((group, groupIndex) => {
              const activeGroup = group.items.some(item => isAdminNavItemActive(item, pathname))
              const expanded = expandedGroups.has(group.key)
              // 侧栏收成图标条时必须显示全部图标，否则被折叠分组会整组消失
              const showItems = isIconBar ? true : expanded

              return (
                <div key={group.key}>
                  {/* 桌面端：分组标题可点击折叠/展开；侧栏收起时只保留分隔线 */}
                  {!isMobileView && !isCollapse && (
                    <button
                      type="button"
                      onClick={() => toggleGroup(group.key)}
                      aria-expanded={expanded}
                      className={`group mx-2 flex w-[calc(100%-1rem)] items-center justify-between rounded-lg px-3 pb-1.5 text-xs font-semibold tracking-wider text-[rgb(var(--text-muted))] transition-colors hover:text-[rgb(var(--primary))] ${
                        groupIndex === 0 ? 'pt-1' : 'pt-4'
                      }`}
                    >
                      <span>{group.label}</span>
                      <ChevronDown
                        className={`h-3.5 w-3.5 shrink-0 opacity-55 transition-all duration-200 group-hover:opacity-100 ${
                          expanded ? 'rotate-180' : ''
                        }`}
                      />
                    </button>
                  )}
                  {!isMobileView && isCollapse && groupIndex > 0 && (
                    <div className="mx-3 my-2 border-t border-[rgb(var(--border))]" />
                  )}

                  {/* 移动端：分组标题同样可独立折叠/展开 */}
                  {isMobileView && (
                    <button
                      type="button"
                      onClick={() => toggleGroup(group.key)}
                      aria-expanded={expanded}
                      className={`group mx-2 mt-1 flex w-[calc(100%-1rem)] items-center justify-between rounded-lg px-3 py-2 text-xs font-semibold tracking-wider transition-colors ${
                        activeGroup
                          ? 'text-[rgb(var(--primary))]'
                          : 'text-[rgb(var(--text-muted))] hover:text-[rgb(var(--primary))]'
                      }`}
                    >
                      <span>{group.label}</span>
                      <ChevronDown
                        className={`h-3.5 w-3.5 shrink-0 opacity-55 transition-all duration-200 group-hover:opacity-100 ${
                          expanded ? 'rotate-180' : ''
                        }`}
                      />
                    </button>
                  )}

                  {showItems && (
                    <ul className={`${isMobileView ? 'pb-1' : ''} mt-0.5 space-y-0.5 px-2`}>
                      {group.items.map(item => {
                        const active = isAdminNavItemActive(item, pathname)
                        const Icon = item.icon
                        return (
                          <li key={item.key}>
                            <Link
                              href={item.href}
                              prefetch
                              title={item.label}
                              aria-current={active ? 'page' : undefined}
                              onClick={closeMobileMenu}
                              className={`group relative flex items-center rounded-xl text-sm transition-colors duration-200 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[rgb(var(--primary))] ${
                                isIconBar
                                  ? 'mx-auto h-10 w-10 justify-center px-0'
                                  : 'h-11 gap-3 px-3'
                              } ${
                                active
                                  ? 'bg-[rgb(var(--primary)/0.1)] font-semibold text-[rgb(var(--primary))]'
                                  : 'font-medium text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))]'
                              }`}
                            >
                              {/* 激活项左侧强调条（非图标条态） */}
                              {active && !isIconBar && (
                                <span
                                  aria-hidden="true"
                                  className="absolute -left-2 top-1/2 h-5 w-[3px] -translate-y-1/2 rounded-r-full bg-[rgb(var(--primary))]"
                                />
                              )}
                              <NavItemInner
                                active={active}
                                icon={<Icon size={18} />}
                                label={item.label}
                                isCollapse={isCollapse}
                                isMobileView={isMobileView}
                                onPending={handleNavPending}
                              />
                            </Link>
                          </li>
                        )
                      })}
                    </ul>
                  )}
                </div>
              )
            })}
          </div>
        </nav>
      </aside>

      <div className="flex-1 flex flex-col overflow-hidden">
        <header className="bg-[rgb(var(--bg))] backdrop-blur-sm text-[rgb(var(--text))] h-14 z-20 grid grid-cols-[1fr_auto_1fr] items-center gap-2 px-4 sm:px-6">
          <div className="flex items-center justify-self-start">
            {isMobileView && (
              <button
                type="button"
                onClick={() => setIsMobileMenuOpen(prev => !prev)}
                aria-label={isMobileMenuOpen ? '关闭菜单' : '打开菜单'}
                aria-expanded={isMobileMenuOpen}
                className="grid h-9 w-9 place-items-center rounded-lg text-[rgb(var(--primary))] transition-colors hover:bg-[rgb(var(--hover))] focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[rgb(var(--primary))]"
              >
                {isMobileMenuOpen ? <X size={22} /> : <Menu size={22} />}
              </button>
            )}
          </div>

          <div
            className={`justify-self-center truncate font-semibold text-[rgb(var(--primary))] ${
              isMobileView ? 'max-w-[55vw] text-base' : isTabletView ? 'text-lg' : 'text-xl'
            }`}
          >
            博客后台管理系统
          </div>

          <div className="flex items-center gap-3 justify-self-end">
            {/* 主题切换按钮 */}
            <ThemeToggleButton
              theme={theme}
              animate={animateThemeToggle}
              onToggle={handleThemeToggle}
            />
            
            <div
              ref={avatarRef}
              className="relative flex items-center cursor-pointer"
              onClick={e => {
                e.stopPropagation()
                setShowUserOptions(!showUserOptions)
              }}
            >
              <div className="relative w-9 h-9 rounded-full overflow-hidden border-2 border-[rgb(var(--border))] transition-transform duration-300 hover:scale-110">
                <Image
                  src={userInfo?.avatar || ASSETS.DEFAULT_AVATAR}
                  alt="用户头像"
                  fill
                  sizes="36px" // 头像固定36px(9*4)大小
                  className="object-cover"
                />
              </div>
            </div>
          </div>
        </header>

        {/* 使用createPortal将下拉框挂载到body */}
        {showUserOptions &&
          typeof document !== 'undefined' &&
          createPortal(
            <div
              ref={portalRef}
              style={{
                position: 'absolute',
                top: dropdownPosition.top,
                left: dropdownPosition.left,
                width: dropdownPosition.width,
                zIndex: Z_INDEX.LIVE2D // 全局最高层级
              }}
              className="bg-[rgb(var(--card))] rounded-lg shadow-sm py-1 border border-[rgb(var(--border))] overflow-visible"
            >
              <div className="px-4 py-2 text-sm text-[rgb(var(--primary))] font-medium">
                {userInfo?.nickname || '管理员'}
              </div>
              <div
                className="px-4 py-2 text-sm text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] cursor-pointer transition-colors"
                onClick={goToHomePage}
              >
                返回首页
              </div>
              {token ? (
                <div
                  className="px-4 py-2 text-sm text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] cursor-pointer transition-colors"
                  onClick={() => {
                    onLogout()
                    setShowUserOptions(false)
                  }}
                >
                  退出登录
                </div>
              ) : (
                <div
                  className="px-4 py-2 text-sm text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] cursor-pointer transition-colors"
                  onClick={goToLogin}
                >
                  登录
                </div>
              )}
            </div>,
            document.body // 挂载到body元素
          )}

        <main
          className={`flex-1 overflow-auto ${
            isMobileView ? 'p-0' : isTabletView ? 'p-1' : 'p-1'
          } bg-[rgb(var(--bg))] z-10`}
        >
          {children}
        </main>
      </div>
    </div>
  )
}

export default AdminHeader