#!/usr/bin/env node
/**
 * 禁止业务源码再散落写死对外域名。
 * 唯一事实源：config/domains.json；各端由 scripts/sync-config.mjs 生成。
 *
 * 允许：生成的 domains 文件、测试、文档、AndroidManifest 的 App Links host、注释行。
 */
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')

const roots = [
  'web/src',
  'web/middleware.ts',
  'web/next.config.ts',
  'android/app/src/main/java',
  'android/app/build.gradle.kts',
  'flutter/lib',
  'apps/photo-wall/src',
  'apps/photo-wall/public',
  'apps/chat-client/src',
  'admin-file/server.js',
  'admin-file/lib',
  'server/src/main/java',
  'server/src/main/resources',
  'chat-server/src',
  'mcp-server/src',
  'judge-server/src',
]

const exts = new Set(['.ts', '.tsx', '.js', '.mjs', '.jsx', '.kt', '.java', '.dart', '.vue', '.html', '.properties'])
const skipFile = [
  /domains\.generated\./,
  /AppDomains\.kt$/,
  /app_domains\.dart$/,
  /domains\.properties$/,
  /AndroidManifest\.xml$/,
  /(^|\/)(__tests__|tests?)(\/|$)/,
  /\.test\./,
  /\.spec\./,
  /\.md$/,
]
const skipLine = /^\s*(\/\/|\/\*|\*|#|<!--)/
const domainPattern = /\b(?:https?:\/\/)?(?:www\.)?(?:hanphone\.cn|hanphone\.top)\b(?:\/[^\s"'`)]*)?/g
// 兼容旧文件域的显式声明由 config/domains.json 统一管理；源码里只允许通过生成常量引用
const allowedInline = [
  // 测试/兼容说明之外的极少数历史常量可在这里逐条记录并说明原因
]

function walk(entry, out) {
  const full = path.join(root, entry)
  if (!fs.existsSync(full)) return
  const stat = fs.statSync(full)
  if (stat.isFile()) {
    out.push(path.relative(root, full))
    return
  }
  for (const name of fs.readdirSync(full)) {
    walk(path.join(entry, name), out)
  }
}

const files = []
for (const entry of roots) walk(entry, files)

const violations = []
for (const rel of files.sort()) {
  if (!exts.has(path.extname(rel))) continue
  if (skipFile.some((re) => re.test(rel))) continue
  const lines = fs.readFileSync(path.join(root, rel), 'utf8').split(/\r?\n/)
  lines.forEach((line, idx) => {
    if (skipLine.test(line)) return
    const matches = line.match(domainPattern)
    if (!matches) return
    for (const match of matches) {
      if (allowedInline.some((item) => item.file === rel && line.includes(item.match))) continue
      violations.push({ file: rel, line: idx + 1, match, text: line.trim().slice(0, 160) })
    }
  })
}

if (violations.length === 0) {
  console.log('✓ 未发现散落的硬编码域名')
  process.exit(0)
}
console.error(`✗ 发现 ${violations.length} 处硬编码域名（请改为 import config/domains.json 生成常量）：`)
for (const v of violations) {
  console.error(`  ${v.file}:${v.line}  ${v.match}\n    ${v.text}`)
}
process.exit(1)
