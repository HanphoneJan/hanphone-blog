// 将 pdfjs-dist 的 worker 复制到 public，供站内 PDF 阅读器按同源路径加载。
// 必须与 pdfjs-dist 版本一致；由 predev / prebuild 自动执行。
import { copyFileSync, existsSync, mkdirSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const webRoot = join(dirname(fileURLToPath(import.meta.url)), '..')
const src = join(webRoot, 'node_modules', 'pdfjs-dist', 'build', 'pdf.worker.min.mjs')
const dest = join(webRoot, 'public', 'pdf.worker.min.mjs')

if (!existsSync(src)) {
  console.error(`[copy-pdf-worker] 未找到 ${src}，请先安装依赖（pnpm install）`)
  process.exit(1)
}
mkdirSync(dirname(dest), { recursive: true })
copyFileSync(src, dest)
console.log('[copy-pdf-worker] public/pdf.worker.min.mjs 已更新')
