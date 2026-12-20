'use client'

import { useState, useEffect, useRef } from 'react'
import { createPortal } from 'react-dom'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { X, Loader2, Eye, EyeOff } from 'lucide-react'
import { ENDPOINTS } from '@/lib/api'
import { authRegister } from '@/lib/authApi'
import { useUser } from '@/contexts/UserContext'
import { useTheme } from '@/contexts/ThemeProvider'
import { useSiteConfig } from '@/contexts/SiteConfigContext'
import { alertSuccess, alertError } from '@/lib/Alert'
import ModalOverlay from '@/components/shared/ModalOverlay'
import { ImageField } from '@/components/shared'
import { getSafeRedirect } from '@/lib/authRedirect'
import md5 from 'md5'
import Compressor from 'compressorjs' // 引入compressorjs
import { TIME, VALIDATION, IMAGE, Z_INDEX, USER_TYPE, API_CODE, STORAGE_KEYS } from '@/lib/constants'
import { AUTH_LABELS } from '@/lib/labels'

// 用户数据类型定义
interface User {
  username: string
  nickname: string
  avatar: string
  email: string
  password: string
  /** md5(密码)，只用来说明 password 是明文（服务端做 Argon2id） */
  passwordMd5?: string
  captcha?: string
  type: number
  loginProvince?: string
  loginCity?: string
  loginLat?: number
  loginLng?: number
}

// 表单数据类型定义
interface FormData {
  nickname: string
  username: string
  password: string
  email: string
  captcha: string
}

// 错误信息类型
interface FormErrors {
  nickname?: string
  username?: string
  password?: string
  email?: string
  captcha?: string
}

interface RegisterFormProps {
  /** 弹窗是否可见；page 模式下忽略 */
  visible?: boolean
  /** 弹窗关闭回调；page 模式下不调用 */
  onClose?: () => void
  /** modal（Header 弹窗，默认）或 page（独立注册页） */
  mode?: 'modal' | 'page'
  /** page 模式注册成功后的站内跳转目标 */
  redirectTo?: string
}

// 压缩头像（与原先注册页行为一致：统一转 JPEG、限制尺寸、保留原文件名）
function compressAvatar(file: File): Promise<File> {
  return new Promise((resolve, reject) => {
    const originalName = file.name.substring(0, file.name.lastIndexOf('.')) || file.name
    new Compressor(file, {
      quality: IMAGE.COMPRESS_QUALITY,
      maxWidth: IMAGE.MAX_WIDTH,
      maxHeight: IMAGE.MAX_HEIGHT,
      mimeType: IMAGE.DEFAULT_MIME_TYPE,
      convertSize: IMAGE.CONVERT_SIZE,
      success: compressedResult => {
        resolve(
          new File([compressedResult], `${originalName}.${IMAGE.DEFAULT_EXTENSION}`, {
            type: IMAGE.DEFAULT_MIME_TYPE,
            lastModified: Date.now()
          })
        )
      },
      error: () => reject(new Error(AUTH_LABELS.AVATAR_COMPRESS_FAIL))
    })
  })
}

const RegisterForm: React.FC<RegisterFormProps> = ({
  visible = false,
  onClose,
  mode = 'modal',
  redirectTo
}) => {
  const isPage = mode === 'page'
  const router = useRouter()
  const { setUserInfo, setToken } = useUser()
  const { theme } = useTheme()
  const { config } = useSiteConfig()
  const siteName = config.seo.name
  const [formData, setFormData] = useState<FormData>({
    nickname: '',
    username: '',
    password: '',
    email: '',
    captcha: ''
  })
  const [errors, setErrors] = useState<FormErrors>({})
  const [countdown, setCountdown] = useState(0)
  const [avatarUrl, setAvatarUrl] = useState('')
  const [uploading, setUploading] = useState(false)
  const [submitting, setSubmitting] = useState(false)
  const [showPassword, setShowPassword] = useState(false)
  const formRef = useRef<HTMLFormElement>(null)

  // 跳转目标只接受站内路径，避免开放重定向
  const safeTarget = getSafeRedirect(redirectTo)
  const loginHref = redirectTo ? `/login?next=${encodeURIComponent(safeTarget)}` : '/login'

  // 验证码倒计时
  useEffect(() => {
    if (countdown > 0) {
      const timer = setTimeout(() => setCountdown(countdown - 1), TIME.COUNTDOWN_INTERVAL)
      return () => clearTimeout(timer)
    }
  }, [countdown])

  // 当visible变化时重置表单（仅弹窗模式）
  useEffect(() => {
    if (isPage || visible) return
    resetForm()
  }, [isPage, visible])

  // Esc 关闭弹窗（page 模式没有弹窗，不监听）
  useEffect(() => {
    if (isPage || !visible) return
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose?.()
    }
    window.addEventListener('keydown', handleKeyDown)
    return () => window.removeEventListener('keydown', handleKeyDown)
  }, [isPage, visible, onClose])

  // 修复Headers类型错误的API请求函数
  const fetchData = async (url: string, method: string = 'GET', data?: unknown) => {
    try {
      // 初始化选项对象
      const options: RequestInit = { method }

      // 处理请求头
      if (!(data instanceof FormData)) {
        options.headers = {
          'Content-Type': 'application/json'
        }
      }

      // 处理请求体
      if (data) {
        // 上传文件时特殊处理
        if (data instanceof FormData) {
          delete options.headers
          options.body = data
        } else {
          options.body = JSON.stringify(data)
        }
      }

      const res = await fetch(url, options)
      console.log('res' + res)
      const result = await res.json()

      return result
    } catch (error) {
      console.log(`Error ${method} ${url}:`, error)
      throw error
    }
  }

  const handleInputChange = (e: React.ChangeEvent<HTMLInputElement>) => {
    const { name, value } = e.target
    setFormData(prev => ({ ...prev, [name]: value }))

    if (errors[name as keyof FormErrors]) {
      setErrors(prev => ({ ...prev, [name]: undefined }))
    }
  }

  const validateForm = (): FormErrors => {
    const newErrors: FormErrors = {}

    if (!formData.nickname) {
      newErrors.nickname = '请输入昵称'
    } else if (formData.nickname.length < VALIDATION.NICKNAME_MIN || formData.nickname.length > VALIDATION.NICKNAME_MAX) {
      newErrors.nickname = `长度在${VALIDATION.NICKNAME_MIN}-${VALIDATION.NICKNAME_MAX}个字符之间`
    }

    if (!formData.username) {
      newErrors.username = '请输入用户名'
    } else if (formData.username.length < VALIDATION.USERNAME_MIN || formData.username.length > VALIDATION.USERNAME_MAX) {
      newErrors.username = `长度在${VALIDATION.USERNAME_MIN}-${VALIDATION.USERNAME_MAX}个字符之间`
    }

    if (!formData.password) {
      newErrors.password = '请输入密码'
    } else if (formData.password.length < VALIDATION.PASSWORD_MIN || formData.password.length > VALIDATION.PASSWORD_MAX) {
      newErrors.password = `长度在${VALIDATION.PASSWORD_MIN}到${VALIDATION.PASSWORD_MAX}个字符`
    }

    if (!formData.email) {
      newErrors.email = '请输入邮箱'
    } else if (!VALIDATION.EMAIL_REGEX.test(formData.email)) {
      newErrors.email = '请输入有效的邮箱地址'
    }

    if (!formData.captcha) {
      newErrors.captcha = '请输入验证码'
    } else if (formData.captcha.length !== VALIDATION.CAPTCHA_LENGTH) {
      newErrors.captcha = `验证码长度为${VALIDATION.CAPTCHA_LENGTH}位`
    }

    setErrors(newErrors)
    return newErrors
  }

  /** 提交失败后把焦点移到第一个出错的输入框 */
  const focusFirstInvalid = (formErrors: object, order: string[]) => {
    const errorMap = formErrors as Record<string, string | undefined>
    const first = order.find(name => errorMap[name])
    if (first) {
      formRef.current?.querySelector<HTMLInputElement>(`input[name="${first}"]`)?.focus()
    }
  }

  // 注册时还没有登录态：头像仍走公开接口 ENDPOINTS.FILE.AVATAR_UPLOAD
  // （不要把 ImageField 默认的登录态上传用在这里）
  const uploadAvatar = async (file: File): Promise<string> => {
    setUploading(true)
    try {
      const compressedFile = await compressAvatar(file)
      const formData = new FormData()
      formData.append('avatar', compressedFile)
      const data = await fetchData(ENDPOINTS.FILE.AVATAR_UPLOAD, 'POST', formData)
      if (!data?.url) {
        throw new Error(AUTH_LABELS.AVATAR_UPLOAD_FAIL)
      }
      alertSuccess(AUTH_LABELS.AVATAR_UPLOAD_SUCCESS)
      return data.url as string
    } finally {
      setUploading(false)
    }
  }

  const getCaptcha = async () => {
    if (!formData.email) {
      setErrors(prev => ({ ...prev, email: '请输入邮箱' }))
      return
    }
    if (!VALIDATION.EMAIL_REGEX.test(formData.email)) {
      setErrors(prev => ({ ...prev, email: '请输入有效的邮箱地址' }))
      return
    }
    try {
      const response = await fetchData(ENDPOINTS.USER.SEND_CAPTCHA, 'POST', {
        email: formData.email,
        scene: 'register'
      })
      if (response.code === API_CODE.SUCCESS) {
        alertSuccess(AUTH_LABELS.CAPTCHA_SENT)
        setCountdown(VALIDATION.CAPTCHA_COUNTDOWN)
      } else {
        alertError(response.message || '获取验证码失败')
      }
    } catch (error) {
      alertError(AUTH_LABELS.CAPTCHA_FAIL)
      console.log('发送验证码错误' + error)
    }
  }

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()

    const formErrors = validateForm()
    if (Object.keys(formErrors).length > 0) {
      focusFirstInvalid(formErrors, ['nickname', 'username', 'password', 'email', 'captcha'])
      return
    }
    if (submitting || uploading) return

    setSubmitting(true)
    try {
      const user: User = {
        ...formData,
        // 明文交给服务端做 Argon2id；passwordMd5 只是标记「这是明文」
        password: formData.password,
        passwordMd5: md5(formData.password),
        avatar: avatarUrl,
        type: USER_TYPE.NORMAL
      }

      const response = await authRegister(user)

      if (response.code === API_CODE.SUCCESS) {
        alertSuccess(AUTH_LABELS.REGISTER_SUCCESS)

        // 使用context的setter方法更新用户状态
        setToken(response.data.token)
        setUserInfo(response.data.user)
        // 与登录保持一致地持久化（否则刷新页面就掉登录，虽然 Cookie 里的会话还在）
        window.localStorage.setItem(STORAGE_KEYS.TOKEN, JSON.stringify(response.data.token))
        window.localStorage.setItem(STORAGE_KEYS.USER_INFO, JSON.stringify(response.data.user))
        window.localStorage.setItem(STORAGE_KEYS.EXPIRE, JSON.stringify(response.data.expire))

        if (isPage) {
          router.push(safeTarget)
        } else {
          // 注册成功后关闭表单
          setTimeout(() => {
            onClose?.()
          }, TIME.SUCCESS_CLOSE_DELAY)
        }
      } else {
        alertError(response.message || AUTH_LABELS.REGISTER_FAIL)
      }
    } catch (error) {
      console.log('注册错误' + error)
      alertError(AUTH_LABELS.REGISTER_FAIL)
    } finally {
      setSubmitting(false)
    }
  }

  const resetForm = () => {
    setFormData({
      nickname: '',
      username: '',
      password: '',
      email: '',
      captcha: ''
    })
    setAvatarUrl('')
    setErrors({})
    setCountdown(0)
  }

  if (!isPage && !visible) return null

  // 当前表单的校验错误合并成一段，供一个 aria-live 区域播报（避免每个 <p> 都直播）
  const liveErrors = [
    errors.nickname,
    errors.username,
    errors.password,
    errors.email,
    errors.captcha
  ].filter(Boolean).join('；')

  const cardContent = (
    <div className={`relative z-10 bg-[rgb(var(--card))] backdrop-blur-sm rounded-xl shadow-lg border border-[rgb(var(--border))] w-full max-w-md flex flex-col transform transition-all duration-300 hover:shadow-xl hover:border-[rgb(var(--primary)/0.5)] ${
      isPage ? '' : 'max-h-[90vh]'
    }`}>
      <div className="flex justify-between items-center px-6 py-4 border-b border-[rgb(var(--border))] shrink-0">
        <h3 className="text-lg font-semibold text-[rgb(var(--primary))]">请注册</h3>
        {!isPage && (
          <button
            type="button"
            onClick={() => onClose?.()}
            aria-label="关闭"
            className="text-[rgb(var(--text-muted))] hover:text-[rgb(var(--primary))] transition-colors"
          >
            <X className="h-5 w-5" />
          </button>
        )}
      </div>

      <form
        ref={formRef}
        noValidate
        onSubmit={handleSubmit}
        className="flex flex-col min-h-0 overflow-hidden"
      >
        <div className={`p-6 ${isPage ? '' : 'overflow-y-auto min-h-0 flex-1'}`}>
        <div className="mb-4">
          <label
            htmlFor="nickname"
            className="block text-sm font-medium text-[rgb(var(--text))] mb-1"
          >
            昵称
          </label>
          <input
            id="nickname"
            name="nickname"
            type="text"
            autoComplete="nickname"
            required
            aria-invalid={!!errors.nickname}
            aria-describedby={errors.nickname ? 'nickname-error' : undefined}
            value={formData.nickname}
            onChange={handleInputChange}
            className={`w-full px-3 py-2 text-base border rounded-md focus:outline-none focus:ring-1 ${
              errors.nickname
                ? 'border-danger focus:ring-danger/50'
                : 'border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:border-[rgb(var(--primary))] focus:ring-[rgb(var(--primary)/0.5)]'
            }`}
          />
          {errors.nickname && (
            <p id="nickname-error" className="mt-1 text-sm text-danger dark:text-danger">{errors.nickname}</p>
          )}
        </div>

        <div className="mb-4">
          <label
            htmlFor="username"
            className="block text-sm font-medium text-[rgb(var(--text))] mb-1"
          >
            用户名
          </label>
          <input
            id="username"
            name="username"
            type="text"
            autoComplete="username"
            required
            aria-invalid={!!errors.username}
            aria-describedby={errors.username ? 'username-error' : undefined}
            value={formData.username}
            onChange={handleInputChange}
            className={`w-full px-3 py-2 text-base border rounded-md focus:outline-none focus:ring-1 ${
              errors.username
                ? 'border-danger focus:ring-danger/50'
                : 'border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:border-[rgb(var(--primary))] focus:ring-[rgb(var(--primary)/0.5)]'
            }`}
          />
          {errors.username && (
            <p id="username-error" className="mt-1 text-sm text-danger dark:text-danger">{errors.username}</p>
          )}
        </div>

        <div className="mb-4">
          <label
            htmlFor="password"
            className="block text-sm font-medium text-[rgb(var(--text))] mb-1"
          >
            密码
          </label>
          <div className="relative">
            <input
              id="password"
              name="password"
              type={showPassword ? 'text' : 'password'}
              autoComplete="new-password"
              required
              aria-invalid={!!errors.password}
              aria-describedby={errors.password ? 'password-error' : undefined}
              value={formData.password}
              onChange={handleInputChange}
              className={`w-full px-3 py-2 pr-11 text-base border rounded-md focus:outline-none focus:ring-1 ${
                errors.password
                  ? 'border-danger focus:ring-danger/50'
                  : 'border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:border-[rgb(var(--primary))] focus:ring-[rgb(var(--primary)/0.5)]'
              }`}
            />
            <button
              type="button"
              onClick={() => setShowPassword(value => !value)}
              aria-pressed={showPassword}
              aria-label={showPassword ? '隐藏密码' : '显示密码'}
              className="absolute inset-y-0 right-0 flex items-center px-3 text-[rgb(var(--text-muted))] hover:text-[rgb(var(--primary))]"
            >
              {showPassword ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
            </button>
          </div>
          {errors.password && (
            <p id="password-error" className="mt-1 text-sm text-danger dark:text-danger">{errors.password}</p>
          )}
        </div>

        <div className="mb-4">
          <label
            htmlFor="email"
            className="block text-sm font-medium text-[rgb(var(--text))] mb-1"
          >
            邮箱
          </label>
          <input
            id="email"
            name="email"
            type="email"
            autoComplete="email"
            required
            aria-invalid={!!errors.email}
            aria-describedby={errors.email ? 'email-error' : undefined}
            value={formData.email}
            onChange={handleInputChange}
            className={`w-full px-3 py-2 text-base border rounded-md focus:outline-none focus:ring-1 ${
              errors.email
                ? 'border-danger focus:ring-danger/50'
                : 'border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:border-[rgb(var(--primary))] focus:ring-[rgb(var(--primary)/0.5)]'
            }`}
          />
          {errors.email && (
            <p id="email-error" className="mt-1 text-sm text-danger dark:text-danger">{errors.email}</p>
          )}
        </div>

        <div className="mb-4">
          <label
            htmlFor="captcha"
            className="block text-sm font-medium text-[rgb(var(--text))] mb-1"
          >
            邮箱验证码
          </label>
          <div className="flex gap-2">
            <input
              id="captcha"
              name="captcha"
              type="text"
              inputMode="numeric"
              autoComplete="one-time-code"
              required
              aria-invalid={!!errors.captcha}
              aria-describedby={errors.captcha ? 'captcha-error' : undefined}
              value={formData.captcha}
              onChange={handleInputChange}
              className={`min-w-0 flex-1 px-3 py-2 text-base border rounded-md focus:outline-none focus:ring-1 ${
                errors.captcha
                  ? 'border-danger focus:ring-danger/50'
                  : 'border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:border-[rgb(var(--primary))] focus:ring-[rgb(var(--primary)/0.5)]'
              }`}
              placeholder="请输入邮箱验证码"
            />
            <button
              type="button"
              onClick={getCaptcha}
              disabled={uploading || countdown > 0}
              className="px-4 py-2 rounded-md focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-[rgb(var(--primary)/0.5)] transition-colors font-semibold text-white bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary)/0.9)] disabled:opacity-50 whitespace-nowrap shrink-0"
            >
              {countdown > 0 ? `重新发送(${countdown}s)` : '获取验证码'}
            </button>
          </div>
          {errors.captcha && (
            <p id="captcha-error" className="mt-1 text-sm text-danger dark:text-danger">{errors.captcha}</p>
          )}
        </div>

        <div className="mb-6">
          <ImageField
            value={avatarUrl}
            onChange={setAvatarUrl}
            label="头像"
            round
            previewSize={96}
            uploadText="上传头像"
            hideUploadButton
            uploader={uploadAvatar}
          />
          <p className="mt-1 text-xs text-[rgb(var(--text-muted))]">
            图片将自动压缩为JPEG格式，最大尺寸{IMAGE.MAX_WIDTH}x{IMAGE.MAX_HEIGHT}px，保持原始文件名
          </p>
        </div>

        </div>

        <div className={`px-6 py-4 border-t border-[rgb(var(--border))] shrink-0 flex ${
          isPage ? '' : 'justify-end'
        }`}>
          <p className="sr-only" aria-live="polite">{liveErrors}</p>
          {!isPage && (
            <button
              type="button"
              onClick={() => onClose?.()}
              className="px-4 py-2 border border-[rgb(var(--border))] rounded-md hover:bg-[rgb(var(--hover))] mr-2 transition-colors text-[rgb(var(--text))]"
            >
              取消
            </button>
          )}
          <button
            type="submit"
            disabled={uploading || submitting}
            className={`${isPage ? 'w-full' : ''} px-4 py-2 rounded-md focus:outline-none focus:ring-2 focus:ring-offset-2 focus:ring-[rgb(var(--primary)/0.5)] disabled:opacity-50 transition-colors font-semibold text-white bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary)/0.9)]`}
          >
            {(uploading || submitting) && <Loader2 className="h-4 w-4 animate-spin inline mr-2" />}
            注册
          </button>
        </div>
      </form>

      {isPage && (
        <div className="px-6 py-3 rounded-b-xl text-center text-sm text-[rgb(var(--text-muted))]">
          <span>已有账号？</span>
          <Link
            href={loginHref}
            className="font-medium text-[rgb(var(--primary))] hover:text-[rgb(var(--primary)/0.8)]"
          >
            登录
          </Link>
          <span className="mx-2 text-[rgb(var(--border))]">·</span>
          <Link href="/" className="hover:text-[rgb(var(--primary))]">
            返回首页
          </Link>
        </div>
      )}
    </div>
  )

  // page 模式：普通居中卡片，无 Portal / 遮罩 / 关闭按钮
  if (isPage) {
    return (
      <div className="min-h-screen text-[rgb(var(--text))] flex items-center justify-center px-4 py-10">
        <div className="w-full max-w-md">
          <div className="mb-6 text-center">
            <Link href="/" className="text-xl font-semibold text-[rgb(var(--primary))]">
              {siteName}
            </Link>
          </div>
          {cardContent}
        </div>
      </div>
    )
  }

  const modalContent = (
    <div className="fixed inset-0 flex items-center justify-center p-4" style={{ zIndex: Z_INDEX.MODAL }}>
      <ModalOverlay onClick={() => onClose?.()} />
      {cardContent}
    </div>
  )

  return typeof document !== 'undefined' ? createPortal(modalContent, document.body) : null
}

export default RegisterForm
