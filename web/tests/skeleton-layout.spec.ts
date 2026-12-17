import { expect, test } from '@playwright/test'

const COMPONENTS = [
  'articleRow',
  'blogCard',
  'essayCard',
  'projectCardLarge',
  'projectCardSmall'
] as const

const WIDTHS = [375, 768, 1280] as const

// 文本/图片真实内容与占位块可能存在字体行高的细微差异；只拦截明显布局漂移
const TOLERANCE: Record<(typeof COMPONENTS)[number], { width: number; height: number }> = {
  articleRow: { width: 4, height: 16 },
  blogCard: { width: 4, height: 16 },
  essayCard: { width: 4, height: 24 },
  projectCardLarge: { width: 4, height: 16 },
  projectCardSmall: { width: 4, height: 16 }
}

for (const width of WIDTHS) {
  test(`骨架与真实组件尺寸同构 @ ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width: Math.max(width + 48, 420), height: 1200 })
    await page.goto('/dev/skeleton-lab')
    await page.locator(`button[data-width="${width}"]`).click()
    await page.waitForLoadState('networkidle').catch(() => {})

    for (const id of COMPONENTS) {
      const skeleton = page.getByTestId(`skeleton-${id}`)
      const content = page.getByTestId(`content-${id}`)
      await skeleton.scrollIntoViewIfNeeded()
      const a = await skeleton.boundingBox()
      const b = await content.boundingBox()
      expect(a, `skeleton ${id} box`).not.toBeNull()
      expect(b, `content ${id} box`).not.toBeNull()
      if (!a || !b) continue
      expect(
        Math.abs(a.width - b.width),
        `${id} width @${width}: skeleton=${a.width} content=${b.width}`
      ).toBeLessThanOrEqual(TOLERANCE[id].width)
      expect(
        Math.abs(a.height - b.height),
        `${id} height @${width}: skeleton=${a.height} content=${b.height}`
      ).toBeLessThanOrEqual(TOLERANCE[id].height)
    }
  })
}
