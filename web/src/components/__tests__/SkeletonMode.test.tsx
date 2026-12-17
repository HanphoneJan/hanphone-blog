import { render, screen } from '@testing-library/react'
import { describe, expect, it, vi } from 'vitest'
import {
  RefreshingContent,
  SkeletonScope,
  SkeletonSlot,
  resolveLoadingState
} from '@/components/shared/SkeletonMode'

describe('SkeletonMode', () => {
  it('骨架态只渲染 fallback，不执行数据读取函数', () => {
    const readData = vi.fn(() => <span>真实内容</span>)
    render(
      <SkeletonScope active>
        <SkeletonSlot fallback={<span>占位</span>}>{readData}</SkeletonSlot>
      </SkeletonScope>
    )

    expect(screen.getByText('占位')).toBeInTheDocument()
    expect(screen.queryByText('真实内容')).not.toBeInTheDocument()
    expect(readData).not.toHaveBeenCalled()
  })

  it('内容态渲染真实内容，不显示 fallback', () => {
    render(
      <SkeletonScope active={false}>
        <SkeletonSlot fallback={<span>占位</span>}>{() => <span>真实内容</span>}</SkeletonSlot>
      </SkeletonScope>
    )

    expect(screen.getByText('真实内容')).toBeInTheDocument()
    expect(screen.queryByText('占位')).not.toBeInTheDocument()
  })

  it('resolveLoadingState 区分首次骨架与保留旧数据的刷新', () => {
    expect(resolveLoadingState({ loading: true, hasData: false })).toEqual({
      showSkeleton: true,
      isRefreshing: false
    })
    expect(resolveLoadingState({ loading: true, hasData: true })).toEqual({
      showSkeleton: false,
      isRefreshing: true
    })
    expect(
      resolveLoadingState({ loading: false, hasData: true, forceSkeleton: true })
    ).toEqual({ showSkeleton: true, isRefreshing: false })
    expect(resolveLoadingState({ loading: false, hasData: true })).toEqual({
      showSkeleton: false,
      isRefreshing: false
    })
  })

  it('RefreshingContent 在刷新时禁用交互并标记 aria-busy', () => {
    const { container, rerender } = render(
      <RefreshingContent refreshing>
        <span>旧内容</span>
      </RefreshingContent>
    )
    const wrapper = container.firstElementChild as HTMLElement
    expect(wrapper).toHaveAttribute('aria-busy', 'true')
    expect(wrapper.className).toContain('pointer-events-none')
    expect(wrapper.className).toContain('opacity-60')

    rerender(
      <RefreshingContent refreshing={false}>
        <span>旧内容</span>
      </RefreshingContent>
    )
    expect(wrapper).not.toHaveAttribute('aria-busy')
    expect(wrapper.className).not.toContain('pointer-events-none')
  })
})
