import { describe, it, expect } from 'vitest'
import { render, screen, fireEvent } from '@testing-library/react'
import StarsClient, { type GithubStarsResponse } from '../StarsClient'
import OpenSourceClient, { type GithubPagesResponse } from '../../opensource/OpenSourceClient'

const starsData: GithubStarsResponse = {
  lastUpdated: '2026-12-18T03:40:00Z',
  count: 2,
  repositories: [
    {
      id: 1,
      name: 'alpha-repo',
      fullName: 'someone/alpha-repo',
      owner: 'someone',
      description: '一个后端的仓库',
      url: 'https://github.com/someone/alpha-repo',
      stars: 100,
      language: 'Python',
      topics: ['backend'],
      updatedAt: '2026-12-01T00:00:00Z',
    },
    {
      id: 2,
      name: 'beta-tool',
      fullName: 'someone/beta-tool',
      owner: 'someone',
      description: '前端工具',
      url: 'https://github.com/someone/beta-tool',
      stars: 50,
      language: 'TypeScript',
      topics: [],
      updatedAt: '2026-12-10T00:00:00Z',
    },
  ],
  tags: { '1': ['后端框架'], '2': ['文档工具'] },
  pinned: [1],
}

const pagesData: GithubPagesResponse = {
  lastUpdated: '2026-12-18T03:40:00Z',
  count: 2,
  projects: [
    {
      name: 'agent-guide',
      url: 'https://hanphonejan.github.io/agent-guide/',
      source: 'main',
      stars: 3,
      description: 'Agent 指南',
    },
    {
      name: 'c-code',
      url: 'https://hanphonejan.github.io/c-code/',
      source: 'main',
      stars: 0,
      description: '',
    },
  ],
}

describe('GitHub Stars 页面', () => {
  it('渲染仓库、标签与置顶分区', () => {
    render(<StarsClient data={starsData} />)
    expect(screen.getAllByText('alpha-repo').length).toBeGreaterThan(0)
    expect(screen.getAllByText('beta-tool').length).toBeGreaterThan(0)
    expect(screen.getByText('置顶仓库')).toBeInTheDocument()
    expect(screen.getAllByRole('button', { name: '后端框架' }).length).toBeGreaterThan(0)
  })

  it('按关键词过滤仓库', () => {
    render(<StarsClient data={starsData} />)
    const input = screen.getByPlaceholderText('搜索仓库名称、描述、标签...')
    fireEvent.change(input, { target: { value: 'sigma' } })
    expect(screen.queryAllByText('alpha-repo')).toHaveLength(0)
    fireEvent.change(input, { target: { value: '后端' } })
    expect(screen.getAllByText('alpha-repo').length).toBeGreaterThan(0)
    expect(screen.queryAllByText('beta-tool')).toHaveLength(0)
  })
})

describe('开源项目页面', () => {
  it('渲染仓库并回退推断描述', () => {
    render(<OpenSourceClient data={pagesData} />)
    expect(screen.getAllByText('agent-guide').length).toBeGreaterThan(0)
    expect(screen.getByText('Agent 指南')).toBeInTheDocument()
    expect(screen.getByText('C语言代码仓库')).toBeInTheDocument()
  })

  it('按名称过滤项目', () => {
    render(<OpenSourceClient data={pagesData} />)
    const input = screen.getByPlaceholderText('搜索项目名称、描述...')
    fireEvent.change(input, { target: { value: 'agent' } })
    expect(screen.getAllByText('agent-guide').length).toBeGreaterThan(0)
    expect(screen.queryAllByText('c-code')).toHaveLength(0)
  })
})
