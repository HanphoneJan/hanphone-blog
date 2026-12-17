'use client'
import Image from 'next/image'
import { useState, useEffect, useCallback } from 'react'
import { motion, AnimatePresence } from 'framer-motion'
import {
  Plus,
  Edit,
  Trash2,
  Loader2,
  Search
} from 'lucide-react'
import { ENDPOINTS } from '@/lib/api'
import apiClient from '@/lib/utils'
import { showAlert } from '@/lib/Alert'
import { ADMIN_TYPE_LABELS, COMMON_LABELS, ADMIN_SYNC_DELETE_IMAGE_LABELS } from '@/lib/labels'
import { ConfirmDialog } from '@/components/shared/ConfirmDialog'
import { SyncDeleteImageToggle } from '@/components/shared/SyncDeleteImageToggle'
import { ImageField } from '@/components/shared/ImageField'
import { useSyncDeleteImage, withSyncDeleteImage } from '@/lib/syncDeleteImage'
import { SkeletonBlock } from '@/components/shared/Skeleton'
import {
  RefreshingContent,
  SkeletonScope,
  SkeletonSlot,
  resolveLoadingState,
} from '@/components/shared/SkeletonMode'
import { useSkeletonPreview } from '@/lib/skeletonPreview'

import {  API_CODE  } from '@/lib/constants'

// 定义分类数据类型
interface Category {
  id: number
  name: string
  pic_url: string
  color?: string
  blogs: { id: number }[]
}

// API调用函数（与标签管理保持一致）
const fetchData = async (url: string, method: string = 'GET', data?: unknown) => {
  try {
    const response = await apiClient({
      url,
      method,
      data: method !== 'GET' ? data : undefined,
      params: method === 'GET' ? data : undefined
    })

    return response.data
  } catch (error) {
    console.log(`Error fetching ${url}:`, error)
    return { code: 500, data: null }
  }
}

export default function CategoryManagement() {
  // 状态管理
  const [categoryList, setCategoryList] = useState<Category[]>([])
  const [filteredCategoryList, setFilteredCategoryList] = useState<Category[]>([])
  const [loading, setLoading] = useState(true)
  const [isDialogOpen, setIsDialogOpen] = useState(false)
  const [currentCategory, setCurrentCategory] = useState<Partial<Category> | null>(null)
  const [formName, setFormName] = useState('')
  const [formPicUrl, setFormPicUrl] = useState('')
  const [confirmDelete, setConfirmDelete] = useState<number | null>(null)
  const [searchKeyword, setSearchKeyword] = useState('')
  // 删除时是否同步删除分类图
  const { syncDeleteImage, setSyncDeleteImage } = useSyncDeleteImage()
  const forceSkeleton = useSkeletonPreview()
  const hasData = categoryList.length > 0
  const { showSkeleton, isRefreshing } = resolveLoadingState({
    loading,
    hasData,
    forceSkeleton,
  })

  // 获取分类列表
  const getFullCategoryList = useCallback(async () => {
    try {
      setLoading(true)
      const res = await fetchData(ENDPOINTS.ADMIN.FULL_TYPE_LIST)

      if (res.code === API_CODE.SUCCESS) {
        // 按博客数量排序（降序）
        const sortedCategories = res.data.sort(
          (a: Category, b: Category) => b.blogs.length - a.blogs.length
        )
        setCategoryList(sortedCategories)
        setFilteredCategoryList(sortedCategories)
      } else {
        console.log(res.message || '获取分类失败')
        showAlert(res.message || ADMIN_TYPE_LABELS.FETCH_FAIL)
      }
    } catch (error) {
      console.log('获取分类列表失败:', error)
      showAlert(ADMIN_TYPE_LABELS.FETCH_LIST_FAIL)
    } finally {
      setLoading(false)
    }
  }, [])

  // 初始化加载数据
  useEffect(() => {
    getFullCategoryList()
  }, [getFullCategoryList])

  // 搜索功能
  useEffect(() => {
    if (!searchKeyword.trim()) {
      setFilteredCategoryList(categoryList)
    } else {
      const keyword = searchKeyword.toLowerCase().trim()
      const filtered = categoryList.filter(category =>
        category.name.toLowerCase().includes(keyword)
      )
      setFilteredCategoryList(filtered)
    }
  }, [searchKeyword, categoryList])

  // 打开新增/编辑对话框
  const handleOpenDialog = (category?: Category) => {
    setIsDialogOpen(true)
    if (category) {
      setCurrentCategory(category)
      setFormName(category.name)
      setFormPicUrl(category.pic_url)
    } else {
      setCurrentCategory(null)
      setFormName('')
      setFormPicUrl('')
    }
  }

  // 关闭对话框
  const handleCloseDialog = () => {
    setIsDialogOpen(false)
  }

  // 提交表单（新增或编辑）
  const handleSaveCategory = async () => {
    if (!formName.trim()) {
      return showAlert(ADMIN_TYPE_LABELS.NAME_REQUIRED)
    }

    try {
      setLoading(true)
      // 统一数据结构，确保被type字段包裹
      const payload = {
        type: {
          id: currentCategory?.id,
          name: formName.trim(),
          pic_url: formPicUrl,
          color: null
        }
      }

      let res
      if (currentCategory?.id) {
        // 更新现有分类
        res = await fetchData(ENDPOINTS.ADMIN.TYPES, 'POST', payload)
      } else {
        // 创建新分类 - 确保数据被type字段包裹
        res = await fetchData(ENDPOINTS.ADMIN.TYPES, 'POST', payload)
      }

      if (res.code === API_CODE.SUCCESS) {
        showAlert(res.message || (currentCategory?.id ? ADMIN_TYPE_LABELS.SAVE_SUCCESS : ADMIN_TYPE_LABELS.CREATE_SUCCESS))
        handleCloseDialog()
        getFullCategoryList()
      } else {
        showAlert(res.message || ADMIN_TYPE_LABELS.OPERATION_FAIL)
      }
    } catch (error) {
      console.error('保存分类失败:', error)
      showAlert(ADMIN_TYPE_LABELS.SAVE_FAIL)
    } finally {
      setLoading(false)
    }
  }

  // 删除分类
  // syncDeleteImage 由页面上的开关传入：false 时只删数据库记录，保留文件服务上的分类图
  const handleDeleteCategory = async (id: number) => {
    try {
      setLoading(true)
      const res = await fetchData(withSyncDeleteImage(`${ENDPOINTS.ADMIN.TYPES}/${id}`, syncDeleteImage), 'DELETE')

      if (res.code === API_CODE.SUCCESS) {
        showAlert(res.message || ADMIN_TYPE_LABELS.DELETE_SUCCESS)
        getFullCategoryList()
      } else {
        showAlert(res.message || COMMON_LABELS.DELETE_FAIL)
      }
    } catch (error) {
      console.error('删除分类失败:', error)
      showAlert(ADMIN_TYPE_LABELS.DELETE_FAIL)
    } finally {
      setLoading(false)
    }
  }

  const categoryRows: Array<{ key: string | number; category?: Category; index: number }> =
    showSkeleton
      ? Array.from({ length: 10 }, (_, index) => ({
          key: `skeleton-${index}`,
          index,
        }))
      : filteredCategoryList.map((category, index) => ({
          key: category.id,
          category,
          index,
        }))

  return (
    <div className="font-sans min-h-screen flex flex-col bg-[rgb(var(--bg))] text-[rgb(var(--text))] relative overflow-hidden">
      {/* 背景装饰 - 已移除 */}

      <main className="flex-1 w-full max-w-7xl mx-auto lg:px-2 lg:py-2 relative z-10">
        {/* 主内容区卡片 */}
        <div className="bg-[rgb(var(--card))] backdrop-blur-sm lg:rounded-xl shadow-sm border border-[rgb(var(--border))] overflow-hidden">
          {/* 操作栏：使用网格布局确保内容始终完全显示在一行 */}
          <div className="py-2 px-6 border-b border-[rgb(var(--border))] grid grid-cols-[auto_1fr_auto_auto] items-center gap-4">
            {/* 标题：固定宽度，保证完整显示 */}
            <h2 className="text-base sm:text-lg md:text-xl text-[rgb(var(--primary))] whitespace-nowrap">
              分类列表
            </h2>

            {/* 搜索框：可伸缩，占据剩余空间 */}
            <div className="relative min-w-[80px]">
              <Search className="absolute left-3 top-1/2 transform -translate-y-1/2 h-4 w-4 text-[rgb(var(--text-muted))]" />
              <input
                type="text"
                value={searchKeyword}
                onChange={e => setSearchKeyword(e.target.value)}
                placeholder="搜索..."
                className="pl-10 pr-4 py-2 rounded-lg border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:outline-none focus:ring-2 focus:ring-[rgb(var(--primary))] transition-all w-full text-sm"
              />
            </div>

            {/* 删除时是否同步删除分类图 */}
            <div className="whitespace-nowrap">
              <SyncDeleteImageToggle checked={syncDeleteImage} onChange={setSyncDeleteImage} />
            </div>

            {/* 新建分类按钮：固定宽度，确保始终可见 */}
            <button
              onClick={() => handleOpenDialog()}
              disabled={loading}
              className={`flex items-center gap-2 px-3 py-2 rounded-lg transition-all duration-300 whitespace-nowrap ${
                loading
                  ? 'bg-[rgb(var(--muted))] text-[rgb(var(--text-muted))]'
                  : 'bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary-hover))] text-white hover:shadow-md'
              }`}
            >
              <Plus className="h-4 w-4" />
              <span className="text-sm hidden sm:block">新建分类</span>
            </button>
          </div>

          {/* 分类列表区域 */}
          <div className="p-3 min-h-[90vh]">
            {!showSkeleton && filteredCategoryList.length === 0 ? (
              // 空状态
              <div className="h-[400px] flex flex-col items-center justify-center text-center">
                <div className="text-[rgb(var(--text-muted))] mb-4">
                  <Plus className="h-12 mx-auto" />
                </div>
                <p className="text-[rgb(var(--text-muted))]">
                  {searchKeyword ? '未找到匹配的分类' : '暂无分类数据'}
                </p>
                {searchKeyword ? (
                  <button
                    onClick={() => setSearchKeyword('')}
                    className="mt-4 px-4 py-2 rounded-lg bg-[rgb(var(--muted))] hover:bg-[rgb(var(--hover))] text-[rgb(var(--text))] transition-colors text-sm"
                  >
                    清除搜索
                  </button>
                ) : (
                  <button
                    onClick={() => handleOpenDialog()}
                    disabled={loading}
                    className="mt-4 px-4 py-2 rounded-lg bg-[rgb(var(--primary))] hover:bg-[rgb(var(--primary-hover))] text-white transition-colors text-sm"
                  >
                    创建第一个分类
                  </button>
                )}
              </div>
            ) : (
              <RefreshingContent refreshing={isRefreshing}>
                <SkeletonScope active={showSkeleton}>
                  <div
                    className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-3 lg:grid-cols-4 xl:grid-cols-5 gap-2"
                    role={showSkeleton ? 'status' : undefined}
                    aria-busy={showSkeleton || undefined}
                    aria-label={showSkeleton ? '正在加载分类列表' : undefined}
                  >
                    {categoryRows.map(row => (
                      // 分类卡片
                      <div
                        key={row.key}
                        className="bg-[rgb(var(--card))] border border-[rgb(var(--border))] rounded-lg px-3 py-2 lg:p-4 hover:bg-[rgb(var(--hover))] transition-all duration-150 hover:shadow-md hover:border-[rgb(var(--primary))]/30 relative group"
                      >
                        {/* 操作按钮（悬停显示） */}
                        <SkeletonSlot fallback={null}>
                          {() => (
                            <div className="absolute right-2 top-2 flex gap-1 opacity-0 group-hover:opacity-100 transition-opacity">
                              <button
                                onClick={() => handleOpenDialog(row.category!)}
                                className="p-1.5 rounded-full text-[rgb(var(--text-muted))] hover:text-[rgb(var(--primary))] hover:bg-[rgb(var(--primary))]/10 transition-colors"
                                title="编辑"
                              >
                                <Edit className="h-4 w-4" />
                              </button>
                              <button
                                onClick={() => setConfirmDelete(row.category!.id)}
                                className="p-1.5 rounded-full text-[rgb(var(--text-muted))] hover:text-red-600 hover:bg-red-500/10 transition-colors"
                                title="删除"
                              >
                                <Trash2 className="h-4 w-4" />
                              </button>
                            </div>
                          )}
                        </SkeletonSlot>

                        {/* 分类内容 */}
                        <div className="pt-1 space-y-1">
                          {/* 序号 */}
                          <div className="flex items-center justify-center mb-2">
                            <SkeletonSlot fallback={<SkeletonBlock className="w-8 h-8 rounded-full" />}>
                              {() => (
                                <div className="w-8 h-8 rounded-full bg-[rgb(var(--primary))]/10 flex items-center justify-center">
                                  <span className="text-[rgb(var(--primary))] font-medium text-sm">
                                    {row.index + 1}
                                  </span>
                                </div>
                              )}
                            </SkeletonSlot>
                          </div>

                          {/* 分类图片 */}
                          <div className="w-24 h-24 rounded-lg overflow-hidden border border-[rgb(var(--border))] mb-2 flex items-center justify-center bg-[rgb(var(--hover))] mx-auto">
                            <SkeletonSlot
                              fallback={<SkeletonBlock className="h-full w-full rounded-lg" />}
                            >
                              {() => (
                                <Image
                                  src={row.category!.pic_url}
                                  alt={row.category!.name}
                                  width={96}
                                  height={96}
                                  className="h-full w-full object-cover transition-transform duration-300 group-hover:scale-105"
                                />
                              )}
                            </SkeletonSlot>
                          </div>

                          {/* 分类名称 - 修改为同一行显示 */}
                          <div className="flex items-center justify-between">
                            <SkeletonSlot
                              fallback={<SkeletonBlock className="h-4 w-14 sm:h-5 sm:w-16" />}
                            >
                              {() => (
                                <p className="font-medium text-[rgb(var(--primary))] text-[clamp(0.8rem,3vw,0.9rem)] sm:text-base">
                                  分类名称
                                </p>
                              )}
                            </SkeletonSlot>
                            <SkeletonSlot
                              fallback={<SkeletonBlock className="h-4 w-14 sm:h-5 sm:w-16" />}
                            >
                              {() => (
                                <p className="text-[rgb(var(--primary))] text-[clamp(0.8rem,3vw,0.9rem)] sm:text-base">
                                  {row.category!.name}
                                </p>
                              )}
                            </SkeletonSlot>
                          </div>

                          {/* 关联博客 - 同一行显示 */}
                          <div className="flex items-center justify-between">
                            <SkeletonSlot
                              fallback={<SkeletonBlock className="h-4 w-14 sm:h-5 sm:w-16" />}
                            >
                              {() => (
                                <p className="text-[rgb(var(--text-muted))] text-[clamp(0.8rem,3vw,0.9rem)] sm:text-base">
                                  关联博客
                                </p>
                              )}
                            </SkeletonSlot>
                            <SkeletonSlot
                              fallback={<SkeletonBlock className="h-4 w-10 sm:h-5 sm:w-12" />}
                            >
                              {() => (
                                <p className="text-green-500 text-[clamp(0.8rem,3vw,0.9rem)] sm:text-base">
                                  {row.category!.blogs.length} 篇
                                </p>
                              )}
                            </SkeletonSlot>
                          </div>
                        </div>
                      </div>
                    ))}
                  </div>
                </SkeletonScope>
              </RefreshingContent>
            )}
          </div>
        </div>
      </main>

      {/* 编辑/创建分类对话框 */}
      <AnimatePresence>
        {isDialogOpen && (
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            className="fixed inset-0 bg-[rgb(var(--overlay))]/50 flex items-center justify-center z-50 p-4"
          >
            <motion.div
              initial={{ scale: 0.9, opacity: 0 }}
              animate={{ scale: 1, opacity: 1 }}
              exit={{ scale: 0.9, opacity: 0 }}
              transition={{ type: 'spring', damping: 25, stiffness: 300 }}
              className="bg-[rgb(var(--card))] rounded-xl border border-[rgb(var(--border))] w-full max-w-md p-5 sm:p-6"
            >
            <h3 className="text-base sm:text-lg font-semibold text-[rgb(var(--primary))] mb-4">
              {currentCategory?.id ? '编辑分类' : '新建分类'}
            </h3>

            <div className="space-y-4">
              {/* 分类名称输入 */}
              <div>
                <label className="block text-sm text-[rgb(var(--text))] mb-1">分类名称</label>
                <input
                  type="text"
                  value={formName}
                  onChange={e => setFormName(e.target.value)}
                  className="w-full px-4 py-2 rounded-lg border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] focus:outline-none focus:ring-2 focus:ring-[rgb(var(--primary))] transition-all"
                  placeholder="请输入分类名称"
                />
              </div>

              {/* 图片区域：上传 + 手填 URL */}
              <ImageField
                value={formPicUrl}
                onChange={setFormPicUrl}
                namespace="blog/type"
                label="分类封面"
                aspectRatio={16 / 9}
                hint="上传本地图片或填入图片地址，二者选其一即可。"
              />
            </div>

            <div className="flex justify-end gap-3 mt-6">
              <motion.button
                whileHover={{ scale: 1.02 }}
                whileTap={{ scale: 0.98 }}
                onClick={handleCloseDialog}
                className="px-3 sm:px-4 py-2 rounded-md border border-[rgb(var(--border))] bg-[rgb(var(--card))] text-[rgb(var(--text))] hover:bg-[rgb(var(--hover))] transition-colors text-sm"
              >
                取消
              </motion.button>
              <motion.button
                whileHover={{ scale: 1.02 }}
                whileTap={{ scale: 0.98 }}
                onClick={handleSaveCategory}
                disabled={loading}
                className="px-3 sm:px-4 py-2 rounded-md bg-[rgb(var(--primary))] text-white hover:bg-[rgb(var(--primary-hover))] transition-colors flex items-center gap-2 text-sm"
              >
                {loading && <Loader2 className="h-4 w-4 animate-spin" />}
                提交
              </motion.button>
            </div>
          </motion.div>
        </motion.div>
      )}
      </AnimatePresence>

      {/* 删除确认弹窗 */}
      <ConfirmDialog
        isOpen={confirmDelete !== null}
        title="确认删除"
        message={
          syncDeleteImage
            ? ADMIN_SYNC_DELETE_IMAGE_LABELS.CONFIRM_WITH_IMAGE('该分类')
            : ADMIN_SYNC_DELETE_IMAGE_LABELS.CONFIRM_KEEP_IMAGE('该分类')
        }
        confirmText="确认删除"
        cancelText="取消"
        variant="danger"
        onConfirm={() => {
          handleDeleteCategory(confirmDelete!)
          setConfirmDelete(null)
        }}
        onCancel={() => setConfirmDelete(null)}
      />

    </div>
  )
}