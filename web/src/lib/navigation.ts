import {
  Archive,
  BookOpen,
  Code,
  Compass,
  FileText,
  FolderGit2,
  Gamepad2,
  Github,
  Home,
  ImageIcon,
  Library,
  Link,
  MessageCircle,
  MessageSquare,
  Music,
  Send,
  Star,
  TrendingUp,
  User,
  UserCircle,
  Wrench,
  type LucideIcon
} from 'lucide-react'

export interface MenuItem {
  id: number
  authName: string
  path: string
  enName: string
  icon: LucideIcon
  children?: MenuItem[]
  newTab?: boolean
}

/**
 * 顶部导航唯一配置源（桌面端/移动端共用）。
 *
 * 分组按信息架构拆开「发现」（技术热点/开源）与「资源」（文库/影音），
 * 友链归入「关于」；随笔等单页入口保持一级直达，不为了层级对称硬造子页面。
 */
export const MENU_ITEMS: MenuItem[] = [
  { id: 1, authName: '首页', enName: 'home', path: '', icon: Home },
  { id: 2, authName: '归档', enName: 'archive', path: 'blog', icon: Archive },
  {
    id: 3,
    authName: '项目',
    enName: 'projects',
    path: 'projects',
    icon: Github,
    children: [
      { id: 31, authName: '完整项目', enName: 'full-projects', path: 'projects', icon: Github },
      { id: 32, authName: '工具箱', enName: 'tools', path: 'tools', icon: Wrench },
      { id: 33, authName: '小游戏', enName: 'games', path: 'games', icon: Gamepad2 },
      { id: 34, authName: '小练习', enName: 'play', path: 'play', icon: Code }
    ]
  },
  { id: 4, authName: '随笔', enName: 'essays', path: 'essays', icon: FileText },
  {
    id: 5,
    authName: '发现',
    enName: 'discover',
    path: '',
    icon: Compass,
    children: [
      { id: 54, authName: '热点聚合', enName: 'insight', path: 'insight', icon: TrendingUp },
      { id: 55, authName: '开源项目', enName: 'opensource', path: 'opensource', icon: FolderGit2 },
      { id: 56, authName: 'GitHub Stars', enName: 'stars', path: 'stars', icon: Star }
    ]
  },
  {
    id: 6,
    authName: '资源',
    enName: 'resources',
    path: '',
    icon: Library,
    children: [
      { id: 51, authName: '文库', enName: 'docs', path: 'docs', icon: BookOpen },
      { id: 52, authName: '照片墙', enName: 'photo-wall', path: 'atlas', newTab: true, icon: ImageIcon },
      { id: 53, authName: '音乐库', enName: 'music', path: 'music', icon: Music }
    ]
  },
  {
    id: 7,
    authName: '交流',
    enName: 'community',
    path: '',
    icon: MessageCircle,
    children: [
      { id: 61, authName: '留言', enName: 'messages', path: 'messages', icon: MessageSquare },
      { id: 62, authName: '聊天室', enName: 'chat', path: 'chat/public', newTab: true, icon: MessageCircle },
      { id: 63, authName: '私信', enName: 'private-messages', path: 'chat', newTab: true, icon: Send }
    ]
  },
  {
    id: 8,
    authName: '关于',
    enName: 'about',
    path: '',
    icon: UserCircle,
    children: [
      { id: 81, authName: '关于我', enName: 'about-me', path: 'about', icon: User },
      { id: 82, authName: '友链', enName: 'links', path: 'links', icon: Link }
    ]
  }
]
