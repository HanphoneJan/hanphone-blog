#!/usr/bin/env node
/**
 * 单一域名配置源：config/domains.json
 *
 * 根据该文件生成各端源码/配置，避免域名散落在业务代码里。
 * 用法：
 *   node scripts/sync-config.mjs          # 写入生成文件
 *   node scripts/sync-config.mjs --check  # 只校验是否一致（CI 用）
 */
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const domains = JSON.parse(fs.readFileSync(path.join(root, 'config/domains.json'), 'utf8'))
const checkOnly = process.argv.includes('--check')

const host = (url) => new URL(url).host

const outputs = {
  'web/src/lib/domains.generated.ts': `/* AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit */
export const DOMAINS = ${JSON.stringify(domains, null, 2)} as const
`,
  'android/app/src/main/java/com/hanphone/blog/AppDomains.kt': `package com.hanphone.blog

/** AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit */
object AppDomains {
    const val SITE = "${domains.site}"
    const val WWW = "${domains.www}"
    const val API = "${domains.api}"
    const val API_LEGACY = "${domains.apiLegacy}"
    const val FILE = "${domains.file}"
    const val NEXT_API = "${domains.nextApi}"
    const val CHAT_API = "${domains.chatApi}"
    const val DOCS = "${domains.docs}"
    const val UPDATE_POLICY = "${domains.updatePolicy}"
    val FILE_LEGACY: List<String> = listOf(${domains.fileLegacy.map((u) => `"${u}"`).join(', ')})
}
`,
  'flutter/lib/core/generated/app_domains.dart': `// AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit
abstract final class AppDomains {
  static const String site = '${domains.site}';
  static const String siteHost = '${host(domains.site)}';
  static const String www = '${domains.www}';
  static const String api = '${domains.api}';
  static const String apiLegacy = '${domains.apiLegacy}';
  static const String file = '${domains.file}';
  static const String nextApi = '${domains.nextApi}';
  static const String chatApi = '${domains.chatApi}';
  static const String docs = '${domains.docs}';
  static const String updatePolicy = '${domains.updatePolicy}';
  static const List<String> fileLegacy = <String>[${domains.fileLegacy.map((u) => `'${u}'`).join(', ')}];
}
`,
  'apps/photo-wall/src/domains.generated.ts': `/* AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit */
export const DOMAINS = ${JSON.stringify(domains, null, 2)} as const
`,
  'apps/chat-client/src/domains.generated.ts': `/* AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit */
export const DOMAINS = ${JSON.stringify(domains, null, 2)} as const
`,
  'admin-file/lib/domains.generated.js': `// AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit
module.exports = ${JSON.stringify(
    {
      site: domains.site,
      www: domains.www,
      docs: domains.docs,
      file: domains.file,
      legacyFile: domains.fileLegacy,
    },
    null,
    2,
  )}
`,
  'server/src/main/resources/domains.properties': `# AUTO-GENERATED from config/domains.json by scripts/sync-config.mjs — do not edit
app.site-url=${domains.site}
app.www-url=${domains.www}
app.api-url=${domains.api}
app.api-legacy-url=${domains.apiLegacy}
app.file-url=${domains.file}
app.docs-url=${domains.docs}
app.file-legacy-urls=${domains.fileLegacy.join(',')}
app.ops-url=${domains.ops}
`,
}

let stale = false
for (const [rel, content] of Object.entries(outputs)) {
  const file = path.join(root, rel)
  const current = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : null
  if (current === content) continue
  stale = true
  if (checkOnly) {
    console.error(`✗ 生成文件与 config/domains.json 不一致: ${rel}`)
  } else {
    fs.mkdirSync(path.dirname(file), { recursive: true })
    fs.writeFileSync(file, content)
    console.log(`✓ 生成 ${rel}`)
  }
}
if (checkOnly && stale) process.exit(1)
if (!stale) console.log('✓ 域名生成文件已是最新')
