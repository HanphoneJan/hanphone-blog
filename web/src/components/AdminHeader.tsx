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
  Sun,
  X,
  Zap
} from 'lucide-react'
import { useUser } from '@/contexts/UserContext'
import { useTheme } from '@/contexts/ThemeProvider'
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
        className={`inline-flex items-center justify-center ${
          isCollapse && !isMobileView ? 'mx-auto' : ''
        } ${active ? 'text-white' : 'text-[rgb(var(--primary))]'}`}
      >
        {pending ? <Loader2 size={20} className="animate-spin" /> : icon}
      </span>
      {(!isCollapse || isMobileView) && (
        <span className={`ml-3 ${isMobileView ? 'font-medium' : ''}`}>{label}</span>
      )}
    </>
  )
}

const AdminHeader: React.FC<AdminHeaderProps> = ({ children }) => {  const router = useRouter()
  const pathname = usePathname() || ''
  const [isCollapse, setIsCollapse] = useState(false)
  const [screenWidth, setScreenWidth] = useState<number>(HOME_CONFIG.INIT_SCREEN_WIDTH)
  const [showUserOptions, setShowUserOptions] = useState(false)
  const [isMobileMenuOpen, setIsMobileMenuOpen] = useState(false)
  // 新增状态管理客户端hydration后的视图判断
  const [isClientHydrated, setIsClientHydrated] = useState(false)
  const [expandedMobileGroups, setExpandedMobileGroups] = useState<Set<AdminNavGroupKey>>(new Set())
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

  const { userInfo, onLogout } = useUser()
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

  const toggleMobileGroup = (key: AdminNavGroupKey) => {
    setExpandedMobileGroups(prev => (prev.has(key) ? new Set() : new Set([key])))
  }

  const toggleMenu = () => {
    if (isMobileView) {
      setIsMobileMenuOpen(!isMobileMenuOpen)
    } else {
      setIsCollapse(!isCollapse)
    }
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

  const screenAdapter = () => {
    const newWidth = window.innerWidth
    setScreenWidth(newWidth)
    // 在大屏幕上自动展开菜单
    if (newWidth > 768 && isCollapse) {
      setIsCollapse(false)
    }
    // 在小屏幕上自动关闭移动菜单
    if (newWidth > 768) {
      setIsMobileMenuOpen(false)
    }
  }

  // 移动端手风琴默认只展开当前页面所在分组
  useEffect(() => {
    const activeGroup = findActiveAdminGroupKey(pathname)
    if (activeGroup) {
      setExpandedMobileGroups(new Set([activeGroup]))
    }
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

  useEffect(() => {
    if (typeof window !== 'undefined') {
      setScreenWidth(window.innerWidth)
    }
  }, [])

  // 仅在客户端hydration完成后才计算视图类型
  const isMobileView = isClientHydrated && screenWidth <= 768
  const isTabletView = isClientHydrated && screenWidth > 768 && screenWidth <= 1024

  // 获取下拉框位置（仅在下拉框打开时计算，避免每次渲染同步读取布局）
  const dropdownPosition = useMemo(
    () => (showUserOptions ? getDropdownPosition() : { top: 0, left: 0, width: 180 }),
    [showUserOptions]
  )

    // 带放射动画的主题切换按钮
    const ThemeToggleButton = () => {
      // 点击触发：先开启动画，再切换主题，动画结束后重置状态
      const handleToggleTheme = () => {
        setAnimateThemeToggle(true)
        toggleTheme()
        // 动画时长 500ms，结束后重置状态避免残留
        setTimeout(() => setAnimateThemeToggle(false), TIME.LONG_PRESS_DURATION)
      }

      // 根据主题返回对应的图标和 aria-label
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
        // 外层容器：相对定位，承载绝对定位的渐变遮罩
        <div className="relative">
          {/* 原有主题切换按钮：z-index 10 确保在遮罩上方，不被遮挡 */}
          <button
            onClick={handleToggleTheme}
            className="relative z-10 p-2 rounded-full bg-[rgb(var(--card))] hover:bg-[rgb(var(--hover))] transition-colors"
            aria-label={getThemeLabel()}
            title={getThemeLabel()}
          >
            {getThemeIcon()}
          </button>

          {/* 放射渐变遮罩：绝对定位，以按钮为中心扩散 */}
          <div
            className={`fixed inset-0 rounded-full z-100 transition-all duration-500 ease-out ${
              animateThemeToggle
                ? 'opacity-100 scale-200' // 动画激活：淡入+放大（从中心扩散）
                : 'opacity-0 scale-0' // 默认状态：隐藏+缩小到中心
            }`}
          />
        </div>
      )
    }

  return (
    <div className="flex w-full h-screen bg-[rgb(var(--bg))] overflow-hidden">
      {/* 顶部导航进度条：点击导航、路由切换进行中时立即显示 */}
      <div id="global-loading-bar" className={navPending ? 'active' : ''} aria-hidden="true" />
      <aside
        className={`z-50 bg-[rgb(var(--bg))] backdrop-blur-sm text-[rgb(var(--text))] transition-all duration-300 shrink-0 border-r border-[rgb(var(--border))] ${
          isMobileView
            ? 'fixed top-16 left-0 h-[calc(100vh-4rem)] z-45 transform transition-transform duration-300'
            : ''
        }`}
        style={{
          width: isMobileView ? '240px' : calculateWidth(),
          minHeight: isMobileView ? 'auto' : '100vh',
          transform: isMobileView
            ? isMobileMenuOpen
              ? 'translateX(0)'
              : 'translateX(-100%)'
            : 'none'
        }}
      >
        <nav
          className={`${
            isMobileView
              ? 'w-full h-full bg-[rgb(var(--card))] border border-[rgb(var(--border))] overflow-y-auto'
              : 'h-full'
          }`}
        >
          <div className="py-4">
            {ADMIN_NAV_GROUPS.map((group, groupIndex) => {
              const activeGroup = group.items.some(item => isAdminNavItemActive(item, pathname))
              const mobileExpanded = expandedMobileGroups.has(group.key)
              const showItems = !isMobileView || mobileExpanded

              return (
                <div key={group.key}>
                  {/* 桌面端：展开显示分组标题，收起只保留分组分隔线 */}
                  {!isMobileView && !isCollapse && (
                    <div
                      className={`px-4 pb-1 text-[11px] font-medium tracking-wider text-[rgb(var(--text-muted))] ${
                        groupIndex === 0 ? 'pt-0' : 'pt-4'
                      }`}
                    >
                      {group.label}
                    </div>
                  )}
                  {!isMobileView && isCollapse && groupIndex > 0 && (
                    <div className="mx-3 my-2 border-t border-[rgb(var(--border))]" />
                  )}

                  {/* 移动端：分组手风琴，只展开一个分组 */}
                  {isMobileView && (
                    <button
                      type="button"
                      onClick={() => toggleMobileGroup(group.key)}
                      aria-expanded={mobileExpanded}
                      className={`mx-2 mt-1 flex w-[calc(100%-1rem)] items-center justify-between rounded-lg px-4 py-2.5 text-sm font-medium transition-colors ${
                        activeGroup
                          ? 'text-[rgb(var(--primary))]'
                          : 'text-[rgb(var(--text-muted))] hover:bg-[rgb(var(--hover))]'
                      }`}
                    >
                      <span>{group.label}</span>
                      <ChevronDown
                        className={`h-4 w-4 transition-transform duration-200 ${
                          mobileExpanded ? 'rotate-180' : ''
                        }`}
                      />
                    </button>
                  )}

                  {showItems && (
                    <ul className={isMobileView ? 'pb-1' : ''}>
                      {group.items.map(item => {
                        const active = isAdminNavItemActive(item, pathname)
                        const Icon = item.icon
                        return (
                          <li key={item.key} className="mx-2">
                            <Link
                              href={item.href}
                              prefetch
                              title={item.label}
                              onClick={closeMobileMenu}
                              className={`flex items-center py-3 px-4 rounded-lg transition-all duration-300 ${
                                active
                                  ? 'bg-[rgb(var(--primary))] text-white'
                                  : 'text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))]'
                              }`}
                            >
                              <NavItemInner
                                active={active}
                                icon={<Icon size={20} />}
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
        <header className="bg-[rgb(var(--bg))] backdrop-blur-sm text-[rgb(var(--text))] h-14 flex items-center justify-between px-4 sm:px-6 z-20">
          <div
            className="cursor-pointer text-[rgb(var(--primary))] font-bold tracking-widest transition-colors hover:text-[rgb(var(--primary)/0.8)] p-2"
            onClick={toggleMenu}
            aria-label={isMobileMenuOpen ? '关闭菜单' : '打开菜单'}
          >
            {isMobileView ? (
              isMobileMenuOpen ? (
                <X size={24} />
              ) : (
                <Menu size={24} />
              )
            ) : (
              <span>|||</span>
            )}
          </div>

          <div
            className={`font-semibold text-[rgb(var(--primary))] truncate ${
              isMobileView ? 'text-base' : isTabletView ? 'text-lg' : 'text-xl'
            }`}
          >
            博客后台管理系统
          </div>

          <div className="flex items-center gap-3">
            {/* 主题切换按钮 */}
            <ThemeToggleButton />
            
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
              <div
                className="px-4 py-2 text-sm text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] cursor-pointer transition-colors"
                onClick={() => {
                  onLogout()
                  setShowUserOptions(false)
                }}
              >
                退出登录
              </div>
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