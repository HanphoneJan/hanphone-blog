#!/usr/bin/env node
/**
 * 网易云歌单归档（只做本机保存，不参与站点播放链路）
 *
 * 数据流：
 *   本机 Next BFF（/next-api/music/）用已配置的网易云 Cookie 换直链
 *     → 音频从网易云 CDN 直接下载到本机
 *     → ffmpeg -c copy 写入 ID3（标题/歌手/专辑/歌词/封面），不重编码
 *
 * 设计约束（见 web/CRON_SETUP.md「音乐归档」）：
 *   - 全串行、零并发；单曲间隔随机、周期性长休息，降低触发网易云风控的概率
 *   - 连续拿不到地址 / 连续 5xx / 连续限流会中止整轮，绝不把风控失败记成“版权不可用”
 *   - 断点续传：每首处理完立即原子写回 manifest.json
 *   - 不接触 Cookie 与 NETEASE_COOKIE_KEY，只调用本机 BFF
 *
 * 用法：
 *   node web/scripts/music-archive.mjs --help
 */

import fs from 'node:fs'
import fsp from 'node:fs/promises'
import path from 'node:path'
import os from 'node:os'
import crypto from 'node:crypto'
import { execFile } from 'node:child_process'
import { promisify } from 'node:util'
import { pipeline } from 'node:stream/promises'
import { Readable } from 'node:stream'

const execFileAsync = promisify(execFile)

const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
const REFERER = 'https://music.163.com/'
const MIN_FREE_BYTES = 5 * 1024 ** 3
const DAY_MS = 24 * 60 * 60 * 1000

/* ------------------------------------------------------------------ */
/* 基础工具                                                           */
/* ------------------------------------------------------------------ */

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
/** 闭区间随机整数 */
const rand = (min, max) => (max <= min ? min : crypto.randomInt(min, max + 1))

class HttpError extends Error {
  constructor(status, message) {
    super(message)
    this.name = 'HttpError'
    this.status = status
  }
}

/** 需要中止整轮（风控/依赖不可用），不是单曲问题 */
class AbortRun extends Error {
  constructor(reason, hint = '') {
    super(reason)
    this.name = 'AbortRun'
    this.reason = reason
    this.hint = hint
  }
}

function humanDuration(seconds) {
  const total = Math.max(0, Math.round(seconds))
  const h = Math.floor(total / 3600)
  const m = Math.floor((total % 3600) / 60)
  const s = total % 60
  return h > 0 ? `${h}h${String(m).padStart(2, '0')}m` : `${m}m${String(s).padStart(2, '0')}s`
}

function humanBytes(bytes) {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B'
  const units = ['B', 'KB', 'MB', 'GB', 'TB']
  let value = bytes
  let i = 0
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024
    i += 1
  }
  return `${value.toFixed(i === 0 ? 0 : 1)} ${units[i]}`
}

function dateStamp(d = new Date()) {
  const pad = (n) => String(n).padStart(2, '0')
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
}

/** 文件名净化：去掉路径分隔符与 Windows 非法字符，限制长度 */
function sanitizeName(input, maxLength = 90) {
  const cleaned = String(input ?? '')
    .replace(/[\u0000-\u001f\u007f]/g, ' ')
    .replace(/[\\/:*?"<>|]/g, '-')
    .replace(/\s+/g, ' ')
    .replace(/^[.\s]+|[.\s]+$/g, '')
    .trim()
  return cleaned.slice(0, maxLength).replace(/[.\s]+$/g, '').trim() || 'untitled'
}

function trackBaseName(song) {
  const title = sanitizeName(song.title || song.id, 80)
  const artist = sanitizeName(song.author || '未知歌手', 40)
  return `[${song.id}] ${title} - ${artist}`
}

/** 原子写：先写临时文件再 rename，避免中断留下半个 JSON */
async function writeJsonAtomic(file, data) {
  const tmp = `${file}.tmp`
  await fsp.writeFile(tmp, JSON.stringify(data, null, 2))
  await fsp.rename(tmp, file)
}

async function sha256File(file) {
  const hash = crypto.createHash('sha256')
  await pipeline(fs.createReadStream(file), hash)
  return hash.digest('hex')
}

/* ------------------------------------------------------------------ */
/* 参数                                                               */
/* ------------------------------------------------------------------ */

function parseArgs(argv) {
  const opts = {
    playlist: '2093306814',
    out: process.env.MUSIC_ARCHIVE_DIR || path.join(os.homedir(), 'music-archive'),
    bff: process.env.MUSIC_BFF_BASE || 'http://127.0.0.1:3000',
    ffmpeg: process.env.FFMPEG_BIN || 'ffmpeg',
    ffprobe: process.env.FFPROBE_BIN || 'ffprobe',
    album: '',
    maxTracks: 250,
    maxMinutes: 150,
    retry: 3,
    unavailableDays: 7,
    subDelayMin: 300,
    subDelayMax: 1200,
    pauseEveryMin: 20,
    pauseEveryMax: 35,
    pauseMin: 60,
    pauseMax: 240,
    delayMin: null,
    delayMax: null,
    initial: false,
    incremental: false,
    dryRun: false,
    verify: false,
    retag: false,
    prune: false,
    help: false,
  }

  const valueFlags = new Set([
    'playlist', 'out', 'bff', 'ffmpeg', 'ffprobe', 'album', 'max-tracks', 'max-minutes', 'retry',
    'unavailable-days', 'delay-min', 'delay-max', 'sub-delay-min', 'sub-delay-max',
    'pause-every-min', 'pause-every-max', 'pause-min', 'pause-max',
  ])
  const boolFlags = new Set([
    'initial', 'incremental', 'dry-run', 'verify', 'retag', 'prune', 'help',
  ])

  for (let i = 2; i < argv.length; i += 1) {
    const raw = argv[i]
    if (!raw.startsWith('--')) throw new Error(`无法识别的参数：${raw}`)
    const key = raw.slice(2)
    if (boolFlags.has(key)) {
      if (key === 'help') opts.help = true
      else if (key === 'initial') opts.initial = true
      else if (key === 'incremental') opts.incremental = true
      else if (key === 'dry-run') opts.dryRun = true
      else if (key === 'verify') opts.verify = true
      else if (key === 'retag') opts.retag = true
      else if (key === 'prune') opts.prune = true
      continue
    }
    if (!valueFlags.has(key)) throw new Error(`无法识别的参数：--${key}`)
    const value = argv[i + 1]
    if (value === undefined || value.startsWith('--')) throw new Error(`参数 --${key} 缺少取值`)
    i += 1
    switch (key) {
      case 'playlist': opts.playlist = value; break
      case 'out': opts.out = value; break
      case 'bff': opts.bff = value; break
      case 'ffmpeg': opts.ffmpeg = value; break
      case 'ffprobe': opts.ffprobe = value; break
      case 'album': opts.album = value; break
      case 'max-tracks': opts.maxTracks = Number(value); break
      case 'max-minutes': opts.maxMinutes = Number(value); break
      case 'retry': opts.retry = Number(value); break
      case 'unavailable-days': opts.unavailableDays = Number(value); break
      case 'delay-min': opts.delayMin = Number(value); break
      case 'delay-max': opts.delayMax = Number(value); break
      case 'sub-delay-min': opts.subDelayMin = Number(value); break
      case 'sub-delay-max': opts.subDelayMax = Number(value); break
      case 'pause-every-min': opts.pauseEveryMin = Number(value); break
      case 'pause-every-max': opts.pauseEveryMax = Number(value); break
      case 'pause-min': opts.pauseMin = Number(value); break
      case 'pause-max': opts.pauseMax = Number(value); break
      default: break
    }
  }

  if (!/^\d+$/.test(opts.playlist)) throw new Error('--playlist 必须是数字歌单 id')
  opts.out = path.resolve(opts.out)
  opts.bff = opts.bff.replace(/\/+$/, '')
  if (Number.isNaN(opts.maxTracks) || opts.maxTracks < 0) throw new Error('--max-tracks 必须是非负整数（0 表示不限）')
  if (Number.isNaN(opts.maxMinutes) || opts.maxMinutes <= 0) throw new Error('--max-minutes 必须是正数')
  if (Number.isNaN(opts.retry) || opts.retry < 1) throw new Error('--retry 至少为 1')
  if (Number.isNaN(opts.unavailableDays) || opts.unavailableDays < 0) throw new Error('--unavailable-days 不能为负')
  if (opts.initial && opts.incremental) throw new Error('--initial 与 --incremental 不能同时使用')
  return opts
}

function printHelp() {
  console.log(`网易云歌单归档

用法：
  node web/scripts/music-archive.mjs [选项]

路径与来源：
  --playlist <id>            歌单 id，默认 2093306814
  --out <dir>                归档根目录，默认 ~/music-archive
  --bff <url>                本机 BFF 地址，默认 http://127.0.0.1:3000
  --ffmpeg <path>            ffmpeg 可执行文件/包装脚本，默认取 FFMPEG_BIN 或 PATH 里的 ffmpeg
  --ffprobe <path>           ffprobe 可执行文件/包装脚本，默认取 FFPROBE_BIN 或 PATH 里的 ffprobe
  --album <name>             写入 ID3 的专辑名，默认「网易云歌单 <id>」

节奏与限额：
  --max-tracks <n>           本轮最多处理多少首，默认 250，0 表示不限
  --max-minutes <n>          本轮最长运行分钟数，默认 150
  --initial                  强制首次/补全模式（8–20s 间隔 + 长休息）
  --incremental              强制增量模式（4–10s 间隔）
  --delay-min/--delay-max    覆盖单曲间隔毫秒数
  --sub-delay-min/max        单曲内部子请求间隔毫秒数，默认 300–1200
  --pause-every-min/max      每多少首安排一次长休息，默认 20–35
  --pause-min/--pause-max    长休息秒数范围，默认 60–240
  --retry <n>                单曲重试次数，默认 3
  --unavailable-days <n>     不可用曲目多少天后重试，默认 7

运行模式：
  --dry-run                  只打印计划，不写盘、不下载
  --verify                   只校验已归档文件的 sha256，不下载
  --retag                    给 tagged=false 的已下载文件补写 ID3
  --prune                    把已移出歌单的曲目移到 _removed/

退出码：0 正常；2 本轮有失败；3 中止（风控/依赖不可用）；4 已有实例在运行
`)
}

/* ------------------------------------------------------------------ */
/* 运行上下文                                                          */
/* ------------------------------------------------------------------ */

const opts = parseArgs(process.argv)
if (opts.help) {
  printHelp()
  process.exit(0)
}

const playlistDir = path.join(opts.out, opts.playlist)
const coversDir = path.join(playlistDir, 'covers')
const tmpDir = path.join(playlistDir, '.tmp')
const removedDir = path.join(playlistDir, '_removed')
const logsDir = path.join(opts.out, 'logs')
const manifestPath = path.join(playlistDir, 'manifest.json')
const lockPath = path.join(opts.out, '.archive.lock')
const runLogPath = path.join(logsDir, `${dateStamp()}.jsonl`)

const state = {
  consecutiveBffErrors: 0,
  consecutiveEmptyUrls: 0,
  rateLimitHits: 0,
  unavailableThisRun: [],
  lowBrTracks: 0,
  brChecked: 0,
  done: 0,
  ok: 0,
  unavailable: 0,
  errors: 0,
  failedIds: [],
}

let manifest = {
  version: 1,
  playlistId: opts.playlist,
  album: '',
  updatedAt: null,
  tracks: {},
}

let hasFfmpeg = false
let hasFfprobe = false
let lockAcquired = false
let startedAt = 0

/* ------------------------------------------------------------------ */
/* 日志                                                               */
/* ------------------------------------------------------------------ */

function log(event, data = {}, message = '') {
  if (message) console.log(message)
  if (opts.dryRun) return
  try {
    fs.appendFileSync(runLogPath, `${JSON.stringify({ ts: new Date().toISOString(), event, ...data })}\n`)
  } catch {
    /* 日志失败不影响归档 */
  }
}

/* ------------------------------------------------------------------ */
/* 锁与清理                                                            */
/* ------------------------------------------------------------------ */

function pidAlive(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return false
  try {
    process.kill(pid, 0)
    return true
  } catch (err) {
    return err.code === 'EPERM'
  }
}

async function acquireLock() {
  try {
    const raw = await fsp.readFile(lockPath, 'utf8')
    const pid = Number.parseInt(raw.trim(), 10)
    if (pidAlive(pid)) {
      console.error(`已有归档实例在运行（pid ${pid}）：${lockPath}`)
      process.exit(4)
    }
    await fsp.rm(lockPath, { force: true })
  } catch (err) {
    if (err.code !== 'ENOENT') throw err
  }
  await fsp.writeFile(lockPath, String(process.pid), { flag: 'wx', mode: 0o600 })
  lockAcquired = true
}

async function releaseLock() {
  if (!lockAcquired) return
  lockAcquired = false
  try {
    await fsp.rm(lockPath, { force: true })
  } catch {
    /* ignore */
  }
}

function saveManifestSync() {
  if (opts.dryRun) return
  try {
    manifest.updatedAt = new Date().toISOString()
    fs.writeFileSync(`${manifestPath}.tmp`, JSON.stringify(manifest, null, 2))
    fs.renameSync(`${manifestPath}.tmp`, manifestPath)
  } catch (err) {
    console.error(`写 manifest 失败：${err.message}`)
  }
}

/* ------------------------------------------------------------------ */
/* BFF 调用                                                            */
/* ------------------------------------------------------------------ */

function bffUrl(params) {
  const url = new URL('/next-api/music/', `${opts.bff}/`)
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, String(value))
  return url
}

async function fetchWithTimeout(url, init = {}, timeoutMs = 25000) {
  return fetch(url, { ...init, signal: AbortSignal.timeout(timeoutMs) })
}

async function bffJson(params, timeoutMs = 25000) {
  let res
  try {
    res = await fetchWithTimeout(bffUrl(params), { headers: { accept: 'application/json' } }, timeoutMs)
  } catch (err) {
    throw new HttpError(0, `BFF 请求失败：${err.message}`)
  }
  if (!res.ok) {
    let message = `HTTP ${res.status}`
    try {
      const body = await res.json()
      if (body?.error) message = String(body.error)
    } catch {
      /* 非 JSON 错误体 */
    }
    throw new HttpError(res.status, message)
  }
  try {
    return await res.json()
  } catch (err) {
    throw new HttpError(0, `BFF 返回非 JSON：${err.message}`)
  }
}

const RATE_HINT = /频繁|限流|too many|rate.?limit|请求过多|blocked/i
function isRateLimited(err) {
  if (err?.status === 403 || err?.status === 429) return true
  return RATE_HINT.test(err?.message || '')
}

function checkFatal() {
  if (state.consecutiveBffErrors >= 5) {
    throw new AbortRun(
      'BFF/网易云接口连续 5 次失败',
      '检查 pm2 的 blog_nextjs 是否在跑、日志里是否有 Cookie 失效',
    )
  }
  if (state.consecutiveEmptyUrls >= 8) {
    throw new AbortRun(
      '连续 8 首拿不到播放地址，Cookie 可能失效或权益异常',
      '先在 admin/personal 检查网易云 Cookie，再手动跑一次验证',
    )
  }
  if (state.rateLimitHits >= 3) {
    throw new AbortRun(
      '连续 3 次触发限流（403/429）',
      '今天先停手，明天把间隔调大再试；不要改 concurrency',
    )
  }
}

async function fetchPlaylist() {
  let lastError = null
  for (let attempt = 1; attempt <= 3; attempt += 1) {
    try {
      const data = await bffJson({ server: 'netease', type: 'playlist', id: opts.playlist }, 30000)
      if (!Array.isArray(data)) throw new HttpError(0, `歌单返回格式异常：${JSON.stringify(data).slice(0, 200)}`)
      return data
    } catch (err) {
      lastError = err
      if (attempt < 3) {
        const wait = rand(10000, 30000)
        log('playlist-retry', { attempt, error: err.message }, `歌单请求失败（${err.message}），${Math.round(wait / 1000)}s 后重试`)
        await sleep(wait)
      }
    }
  }
  throw new AbortRun(`歌单请求失败：${lastError?.message || '未知错误'}`, '确认 Next 进程与网易云 Cookie 状态')
}

/* ------------------------------------------------------------------ */
/* 单曲：直链 / 下载 / 歌词 / 封面 / 标签                                */
/* ------------------------------------------------------------------ */

async function getSongUrl(id) {
  let lastError = null
  for (let attempt = 1; attempt <= opts.retry; attempt += 1) {
    try {
      const data = await bffJson({ server: 'netease', type: 'song', id })
      if (data?.error) throw new HttpError(500, String(data.error))
      state.consecutiveBffErrors = 0
      return data
    } catch (err) {
      lastError = err
      if (err.status === 400) throw err
      if (err.status === 0 || err.status >= 500) state.consecutiveBffErrors += 1
      else state.consecutiveBffErrors = 0

      if (isRateLimited(err)) {
        state.rateLimitHits += 1
        const wait = rand(5 * 60 * 1000, 10 * 60 * 1000)
        log('rate-limit', { id, attempt, error: err.message }, `疑似限流（${err.message}），暂停 ${Math.round(wait / 60000)} 分钟`)
        await sleep(wait)
      } else if (attempt < opts.retry) {
        await sleep(Math.min(60000, 2000 * 2 ** (attempt - 1)) + rand(0, 1000))
      }
      checkFatal()
      if (attempt < opts.retry) log('song-url-retry', { id, attempt, error: err.message })
    }
  }
  throw lastError
}

async function downloadAudio(url, dest, id, attempt = 1) {
  let res
  try {
    res = await fetchWithTimeout(url, {
      headers: { 'User-Agent': UA, Referer: REFERER, accept: '*/*' },
      redirect: 'follow',
    }, 120000)
  } catch (err) {
    throw new HttpError(0, `CDN 连接失败：${err.message}`)
  }

  if (res.status === 403 || res.status === 429) {
    if (attempt <= 2) {
      log('cdn-retry', { id, status: res.status, attempt }, `直链返回 ${res.status}，重新取地址后重试`)
      await sleep(rand(3000, 8000))
      const fresh = await getSongUrl(id)
      if (!fresh.url) throw new HttpError(503, '重新取地址为空')
      return downloadAudio(fresh.url, dest, id, attempt + 1)
    }
    state.rateLimitHits += 1
    checkFatal()
    throw new HttpError(res.status, `CDN 拒绝访问 HTTP ${res.status}`)
  }
  if (!res.ok) throw new HttpError(res.status, `下载失败 HTTP ${res.status}`)

  const expected = Number(res.headers.get('content-length') || 0)
  await fsp.writeFile(dest, '')
  await pipeline(Readable.fromWeb(res.body), fs.createWriteStream(dest))
  const stat = await fsp.stat(dest)
  if (stat.size < 64 * 1024) throw new Error(`文件过小（${stat.size} B）`)
  if (expected && stat.size !== expected) throw new Error(`字节数不符（${stat.size}/${expected}）`)
  return stat.size
}

async function probeDuration(file) {
  if (!hasFfprobe) return null
  try {
    const { stdout } = await execFileAsync(
      opts.ffprobe,
      ['-v', 'error', '-show_entries', 'format=duration', '-of', 'default=nw=1:nk=1', file],
      { timeout: 20000, maxBuffer: 1024 * 1024 },
    )
    const duration = Number.parseFloat(String(stdout).trim())
    return Number.isFinite(duration) ? duration : null
  } catch {
    return null
  }
}

async function getLyric(id) {
  try {
    const data = await bffJson({ server: 'netease', type: 'lrc', id }, 20000)
    return { lyric: typeof data?.lyric === 'string' ? data.lyric : '', tlyric: typeof data?.tlyric === 'string' ? data.tlyric : '' }
  } catch (err) {
    log('lyric-failed', { id, error: err.message })
    return { lyric: '', tlyric: '' }
  }
}

async function downloadImage(url, destBase) {
  const safeUrl = url.replace(/^http:\/\//, 'https://')
  let res
  try {
    res = await fetchWithTimeout(safeUrl, { headers: { 'User-Agent': UA, Referer: REFERER } }, 20000)
  } catch (err) {
    throw new Error(`封面连接失败：${err.message}`)
  }
  if (!res.ok) throw new Error(`封面 HTTP ${res.status}`)
  const buffer = Buffer.from(await res.arrayBuffer())
  if (buffer.length < 512) throw new Error('封面文件过小')
  if (buffer.length > 8 * 1024 * 1024) throw new Error('封面文件过大')
  const ext = /png/i.test(res.headers.get('content-type') || '') ? 'png' : 'jpg'
  const dest = `${destBase}.${ext}`
  await fsp.writeFile(dest, buffer)
  return dest
}

async function getCover(song, id) {
  try {
    const rawPic = song?.pic ? String(song.pic) : ''
    if (/^https?:\/\//i.test(rawPic)) return await downloadImage(rawPic, path.join(coversDir, id))
    const picId = /^\d+$/.test(rawPic) ? rawPic : id
    const res = await fetchWithTimeout(bffUrl({ server: 'netease', type: 'pic', id: picId }), {
      headers: { accept: 'image/*' },
    }, 20000)
    if (!res.ok) throw new Error(`封面 HTTP ${res.status}`)
    const buffer = Buffer.from(await res.arrayBuffer())
    if (buffer.length < 512) throw new Error('封面文件过小')
    const ext = /png/i.test(res.headers.get('content-type') || '') ? 'png' : 'jpg'
    const dest = path.join(coversDir, `${id}.${ext}`)
    await fsp.writeFile(dest, buffer)
    return dest
  } catch (err) {
    log('cover-failed', { id, error: err.message })
    return null
  }
}

async function writeTags({ rawPath, outputPath, coverPath, title, artist, album, lyric }) {
  if (!hasFfmpeg) throw new Error('未安装 ffmpeg')
  const args = ['-y', '-hide_banner', '-loglevel', 'error', '-i', rawPath]
  if (coverPath) args.push('-i', coverPath)
  args.push('-map', '0:a')
  if (coverPath) args.push('-map', '1:v')
  args.push('-c', 'copy', '-id3v2_version', '3')
  args.push('-metadata', `title=${title}`)
  args.push('-metadata', `artist=${artist}`)
  if (album) args.push('-metadata', `album=${album}`)
  if (coverPath) {
    args.push('-metadata:s:v', 'title=Album cover')
    args.push('-metadata:s:v', 'comment=Cover (front)')
  }
  if (lyric) args.push('-metadata', `lyrics=${lyric}`)
  args.push(outputPath)
  await execFileAsync(opts.ffmpeg, args, { timeout: 90000, maxBuffer: 4 * 1024 * 1024 })
}

/* ------------------------------------------------------------------ */
/* manifest                                                           */
/* ------------------------------------------------------------------ */

function trackMeta(song) {
  return {
    title: song.title || '',
    author: song.author || '',
    pic: song.pic || '',
  }
}

function setTrack(id, patch) {
  manifest.tracks[id] = { ...(manifest.tracks[id] || {}), ...patch }
  manifest.updatedAt = new Date().toISOString()
}

function recordUnavailable(song, reason) {
  const id = String(song.id)
  const prev = manifest.tracks[id] || {}
  setTrack(id, {
    ...trackMeta(song),
    status: 'unavailable',
    lastError: reason,
    attempts: (prev.attempts || 0) + 1,
    lastTry: new Date().toISOString(),
  })
  state.unavailableThisRun.push(id)
}

function recordError(song, err) {
  const id = String(song.id)
  const prev = manifest.tracks[id] || {}
  setTrack(id, {
    ...trackMeta(song),
    status: 'error',
    lastError: String(err?.message || err).slice(0, 300),
    attempts: (prev.attempts || 0) + 1,
    lastTry: new Date().toISOString(),
  })
}

/** 中止时回滚本轮被标成 unavailable 的曲目（多为风控或 Cookie 问题，不是版权） */
function rollbackUnavailable() {
  for (const id of state.unavailableThisRun) {
    const rec = manifest.tracks[id]
    if (!rec) continue
    rec.status = 'pending'
    delete rec.lastError
    delete rec.lastTry
  }
  state.unavailableThisRun = []
}

/* ------------------------------------------------------------------ */
/* 单曲主流程                                                          */
/* ------------------------------------------------------------------ */

async function processTrack(song) {
  const id = String(song.id)
  const base = trackBaseName(song)
  const finalPath = path.join(playlistDir, `${base}.mp3`)
  const rawPath = path.join(tmpDir, `${id}.mp3`)
  const taggedPath = path.join(tmpDir, `${id}.tagged.mp3`)
  const album = opts.album || manifest.album || `网易云歌单 ${opts.playlist}`

  const info = await getSongUrl(id)

  if (!info.url) {
    state.consecutiveEmptyUrls += 1
    recordUnavailable(song, 'empty url（版权/会员权益）')
    checkFatal()
    return { status: 'unavailable' }
  }
  state.consecutiveEmptyUrls = 0
  state.rateLimitHits = 0

  const br = Number(info.br || 0)
  state.brChecked += 1
  if (br > 0 && br < 320) state.lowBrTracks += 1

  await sleep(rand(opts.subDelayMin, opts.subDelayMax))
  const bytes = await downloadAudio(info.url, rawPath, id)

  const duration = await probeDuration(rawPath)
  if (hasFfprobe && (duration === null || duration <= 0)) throw new Error('音频校验失败（无法读出时长）')

  await sleep(rand(opts.subDelayMin, opts.subDelayMax))
  const { lyric, tlyric } = await getLyric(id)

  await sleep(rand(opts.subDelayMin, opts.subDelayMax))
  let coverPath = await getCover(song, id)
  if (!coverPath) {
    for (const ext of ['jpg', 'png']) {
      const candidate = path.join(coversDir, `${id}.${ext}`)
      if (fs.existsSync(candidate)) {
        coverPath = candidate
        break
      }
    }
  }

  // 先用临时文件出标签结果，成功后再 rename，避免半个文件覆盖旧归档
  let tagged = false
  try {
    await writeTags({
      rawPath,
      outputPath: taggedPath,
      coverPath,
      title: song.title || id,
      artist: song.author || '未知歌手',
      album,
      lyric,
    })
    await fsp.rename(taggedPath, finalPath)
    tagged = true
  } catch (err) {
    log('tag-failed', { id, error: err.message }, `  ! 写标签失败，保留原始音频：${err.message}`)
    await fsp.rename(rawPath, finalPath)
  }

  await fsp.rm(rawPath, { force: true })
  await fsp.rm(taggedPath, { force: true })

  for (const [suffix, text] of [['lrc', lyric], ['zh.lrc', tlyric]]) {
    const lrcPath = path.join(playlistDir, `${base}.${suffix}`)
    if (text && text.trim()) await fsp.writeFile(lrcPath, text)
    else await fsp.rm(lrcPath, { force: true })
  }

  const stat = await fsp.stat(finalPath)
  const sha256 = await sha256File(finalPath)

  setTrack(id, {
    ...trackMeta(song),
    status: 'ok',
    file: `${base}.mp3`,
    bytes: stat.size,
    sha256,
    br: br > 0 ? br : null,
    durationSec: duration,
    tagged,
    savedAt: new Date().toISOString(),
    attempts: (manifest.tracks[id]?.attempts || 0) + 1,
    lastError: null,
  })

  return { status: 'ok', bytes, br, tagged }
}

/* ------------------------------------------------------------------ */
/* 校验 / 补标签 / 清理                                                 */
/* ------------------------------------------------------------------ */

async function runVerify(playlist) {
  for (const song of playlist) {
    const id = String(song.id)
    const rec = manifest.tracks[id]
    if (!rec || rec.status !== 'ok' || !rec.file) continue
    const file = path.join(playlistDir, rec.file)
    if (!fs.existsSync(file)) {
      setTrack(id, { status: 'error', lastError: '文件丢失' })
      console.log(`✗ ${rec.file}（文件丢失）`)
      state.errors += 1
      continue
    }
    const actual = await sha256File(file)
    if (rec.sha256 && actual !== rec.sha256) {
      setTrack(id, { status: 'error', lastError: 'sha256 不一致' })
      console.log(`✗ ${rec.file}（sha256 不一致）`)
      state.errors += 1
    } else if (!rec.sha256) {
      setTrack(id, { sha256: actual })
      console.log(`· ${rec.file}（补记 sha256）`)
    }
  }
  await writeJsonAtomic(manifestPath, manifest)
  console.log(`校验完成：失败 ${state.errors} 首`)
  return state.errors
}

async function runRetag(playlist) {
  for (const song of playlist) {
    const id = String(song.id)
    const rec = manifest.tracks[id]
    if (!rec || rec.status !== 'ok' || rec.tagged !== false || !rec.file) continue
    const file = path.join(playlistDir, rec.file)
    if (!fs.existsSync(file)) continue

    const base = rec.file.replace(/\.mp3$/i, '')
    let lyric = ''
    const lrcPath = path.join(playlistDir, `${base}.lrc`)
    if (fs.existsSync(lrcPath)) lyric = await fsp.readFile(lrcPath, 'utf8')

    let coverPath = null
    for (const ext of ['jpg', 'png']) {
      const candidate = path.join(coversDir, `${id}.${ext}`)
      if (fs.existsSync(candidate)) {
        coverPath = candidate
        break
      }
    }

    const taggedPath = path.join(tmpDir, `${id}.retag.mp3`)
    try {
      await writeTags({
        rawPath: file,
        outputPath: taggedPath,
        coverPath,
        title: rec.title || song.title || id,
        artist: rec.author || song.author || '未知歌手',
        album: opts.album || manifest.album || `网易云歌单 ${opts.playlist}`,
        lyric,
      })
      await fsp.rename(taggedPath, file)
      const sha256 = await sha256File(file)
      const stat = await fsp.stat(file)
      setTrack(id, { tagged: true, sha256, bytes: stat.size })
      console.log(`✓ 补标签 ${rec.file}`)
    } catch (err) {
      await fsp.rm(taggedPath, { force: true })
      console.log(`✗ 补标签失败 ${rec.file}：${err.message}`)
    }
  }
  await writeJsonAtomic(manifestPath, manifest)
}

async function runPrune(playlist) {
  const keep = new Set(playlist.map((song) => String(song.id)))
  await fsp.mkdir(removedDir, { recursive: true, mode: 0o700 })
  let moved = 0
  for (const [id, rec] of Object.entries(manifest.tracks)) {
    if (keep.has(id) || !rec.file) continue
    const base = rec.file.replace(/\.mp3$/i, '')
    const targets = [
      `${base}.mp3`,
      `${base}.lrc`,
      `${base}.zh.lrc`,
    ]
    for (const name of targets) {
      const from = path.join(playlistDir, name)
      if (!fs.existsSync(from)) continue
      const baseName = path.basename(name)
      const to = path.join(removedDir, baseName)
      await fsp.rename(from, to).catch(async () => {
        await fsp.copyFile(from, to)
        await fsp.rm(from, { force: true })
      })
    }
    delete manifest.tracks[id]
    moved += 1
  }
  await writeJsonAtomic(manifestPath, manifest)
  if (moved > 0) console.log(`已移出 ${moved} 首到 ${removedDir}`)
}

/* ------------------------------------------------------------------ */
/* 计划与汇总                                                          */
/* ------------------------------------------------------------------ */

function resolvePacing(initialMode) {
  const defaults = initialMode
    ? { delayMin: 8000, delayMax: 20000, pauseEveryMin: 20, pauseEveryMax: 35, pauseMin: 60, pauseMax: 240 }
    : { delayMin: 4000, delayMax: 10000, pauseEveryMin: 25, pauseEveryMax: 40, pauseMin: 30, pauseMax: 120 }
  return {
    ...defaults,
    delayMin: opts.delayMin ?? defaults.delayMin,
    delayMax: opts.delayMax ?? defaults.delayMax,
  }
}

function archivedStats(playlist) {
  const ids = new Set(playlist.map((song) => String(song.id)))
  let okTotal = 0
  let okInPlaylist = 0
  for (const [id, rec] of Object.entries(manifest.tracks)) {
    if (rec.status !== 'ok') continue
    okTotal += 1
    if (ids.has(id)) okInPlaylist += 1
  }
  return { okTotal, okInPlaylist, removed: okTotal - okInPlaylist }
}

function pendingTracks(playlist, { retag = false } = {}) {
  const now = Date.now()
  const pending = []
  const seen = new Set()
  for (const song of playlist) {
    const id = String(song.id)
    if (seen.has(id)) continue
    seen.add(id)
    const rec = manifest.tracks[id]
    if (!rec || rec.status !== 'ok') {
      if (rec?.status === 'unavailable' && !retag) {
        const lastTry = Date.parse(rec.lastTry || 0)
        if (Number.isFinite(lastTry) && now - lastTry < opts.unavailableDays * DAY_MS) continue
      }
      pending.push(song)
      continue
    }
    const file = rec.file ? path.join(playlistDir, rec.file) : ''
    if (!file || !fs.existsSync(file)) pending.push(song)
  }
  return pending
}

function summarize(pending, pacing) {
  const perTrack =
    (pacing.delayMin + pacing.delayMax) / 2000 +
    3 * (opts.subDelayMin + opts.subDelayMax) / 2000 +
    2.5 +
    ((pacing.pauseMin + pacing.pauseMax) / 2) / ((pacing.pauseEveryMin + pacing.pauseEveryMax) / 2)

  const limit = opts.maxTracks > 0 ? Math.min(opts.maxTracks, pending.length) : pending.length
  const estimatedMinutes = Math.min(opts.maxMinutes, (limit * perTrack) / 60)
  return { perTrack, limit, estimatedMinutes }
}

/* ------------------------------------------------------------------ */
/* 主流程                                                              */
/* ------------------------------------------------------------------ */

async function main() {
  console.log('网易云歌单归档')
  console.log(`  歌单：${opts.playlist}`)
  console.log(`  目录：${playlistDir}`)
  console.log(`  BFF ：${opts.bff}`)

  // 工具探测（dry-run 也要知道能不能写标签）
  try {
    await execFileAsync(opts.ffmpeg, ['-version'], { timeout: 5000 })
    hasFfmpeg = true
  } catch {
    console.warn('  ! 未找到 ffmpeg，将只保存原始音频（不写 ID3/封面）')
  }
  try {
    await execFileAsync(opts.ffprobe, ['-version'], { timeout: 5000 })
    hasFfprobe = true
  } catch {
    console.warn('  ! 未找到 ffprobe，跳过音频完整性校验（只校验字节数）')
  }

  if (!opts.dryRun) {
    // 检查磁盘与锁之前先建目录
    await fsp.mkdir(playlistDir, { recursive: true, mode: 0o700 })
    await fsp.chmod(playlistDir, 0o700).catch(() => {})
    await fsp.mkdir(coversDir, { recursive: true, mode: 0o700 })
    await fsp.mkdir(logsDir, { recursive: true, mode: 0o700 })

    const free = await fsp.statfs(opts.out).then((s) => Number(s.bavail) * Number(s.bsize)).catch(() => Number.POSITIVE_INFINITY)
    if (free < MIN_FREE_BYTES) {
      console.error(`磁盘剩余 ${humanBytes(free)}，低于 5 GB 安全阈值，退出。`)
      process.exit(3)
    }

    await acquireLock()
    await fsp.rm(tmpDir, { recursive: true, force: true })
    await fsp.mkdir(tmpDir, { recursive: true, mode: 0o700 })
    startedAt = Date.now()
  }

  // dry-run 也要读 manifest，否则估算不出待处理数量
  if (fs.existsSync(manifestPath)) {
    try {
      manifest = { ...manifest, ...JSON.parse(await fsp.readFile(manifestPath, 'utf8')) }
      manifest.tracks ||= {}
    } catch (err) {
      if (!opts.dryRun) console.error(`manifest 解析失败（${err.message}），将重新建立索引；已下载文件不会被删除。`)
      manifest = { version: 1, playlistId: opts.playlist, album: '', updatedAt: null, tracks: {} }
    }
  }
  manifest.playlistId = opts.playlist
  manifest.album = opts.album || manifest.album || `网易云歌单 ${opts.playlist}`

  const playlist = await fetchPlaylist()

  if (opts.verify) {
    if (opts.dryRun) {
      console.log(`待校验：${playlist.filter((s) => manifest.tracks[String(s.id)]?.status === 'ok').length} 首`)
      return 0
    }
    return (await runVerify(playlist)) > 0 ? 2 : 0
  }

  if (opts.retag && !opts.dryRun) await runRetag(playlist)
  if (opts.prune && !opts.dryRun) await runPrune(playlist)

  const archived = archivedStats(playlist)
  const pending = pendingTracks(playlist)
  // 首次补全或大批量补跑（如断点后剩几十首）都走慢档；日常增量才走快档
  const initialMode = opts.initial || (!opts.incremental && pending.length > 50)
  const pacing = resolvePacing(initialMode)
  const plan = summarize(pending, pacing)

  console.log(`  模式：${initialMode ? '首次/补全（慢速）' : '增量'}`)
  console.log(`  节奏：${pacing.delayMin / 1000}–${pacing.delayMax / 1000}s/首，每 ${pacing.pauseEveryMin}–${pacing.pauseEveryMax} 首长休 ${pacing.pauseMin}–${pacing.pauseMax}s`)
  console.log(`  进度：歌单内已归档 ${archived.okInPlaylist}/${playlist.length}，待处理 ${pending.length}${archived.removed > 0 ? `；另有 ${archived.removed} 首已移出歌单（保留）` : ''}`)
  console.log(`  本轮：最多 ${plan.limit} 首，预计 ${Math.ceil(plan.estimatedMinutes)} 分钟（上限 ${opts.maxMinutes} 分钟）`)

  if (opts.dryRun) {
    console.log('\n--dry-run：不下载、不写盘。')
    return 0
  }
  if (pending.length === 0) {
    console.log('没有待处理曲目。')
    return 0
  }

  log('run-start', {
    playlist: opts.playlist,
    mode: initialMode ? 'initial' : 'incremental',
    pending: pending.length,
    limit: plan.limit,
    delayMin: pacing.delayMin,
    delayMax: pacing.delayMax,
  })

  let nextPauseAt = rand(pacing.pauseEveryMin, pacing.pauseEveryMax)
  let sincePause = 0
  let stopReason = 'done'
  const batch = plan.limit > 0 ? pending.slice(0, plan.limit) : pending

  for (let index = 0; index < batch.length; index += 1) {
    if (Date.now() - startedAt > opts.maxMinutes * 60 * 1000) {
      stopReason = 'time-budget'
      break
    }

    await sleep(rand(pacing.delayMin, pacing.delayMax))

    const song = batch[index]
    const id = String(song.id)
    const label = `[${state.done + 1}/${batch.length}] ${song.title || id}`
    const t0 = Date.now()

    try {
      const result = await processTrack(song)
      state.done += 1
      if (result.status === 'ok') {
        state.ok += 1
        await writeJsonAtomic(manifestPath, manifest)
        log('ok', { id, title: song.title, bytes: result.bytes, br: result.br, tagged: result.tagged, ms: Date.now() - t0 })
        console.log(`✓ ${label}  ${humanBytes(result.bytes)}  ${result.br || '?'}kbps${result.tagged ? '' : '（未写标签）'}`)
      } else {
        state.unavailable += 1
        await writeJsonAtomic(manifestPath, manifest)
        log('unavailable', { id, title: song.title })
        console.log(`· ${label}  不可用（版权/会员权益）`)
      }
    } catch (err) {
      if (err instanceof AbortRun) {
        console.error(`\n中止：${err.reason}${err.hint ? `\n处理建议：${err.hint}` : ''}`)
        rollbackUnavailable()
        stopReason = 'abort'
        await writeJsonAtomic(manifestPath, manifest)
        log('abort', { reason: err.reason })
        return 3
      }

      state.done += 1
      state.errors += 1
      state.failedIds.push(id)
      recordError(song, err)
      await writeJsonAtomic(manifestPath, manifest)
      log('error', { id, title: song.title, error: err.message })
      console.log(`✗ ${label}  ${err.message}`)
      checkFatal()
    }

    sincePause += 1
    if (sincePause >= nextPauseAt) {
      const pauseSec = rand(pacing.pauseMin, pacing.pauseMax)
      log('pause', { seconds: pauseSec, done: state.done })
      console.log(`  … 休息 ${pauseSec}s（已完成 ${state.done} 首）`)
      await sleep(pauseSec * 1000)
      sincePause = 0
      nextPauseAt = rand(pacing.pauseEveryMin, pacing.pauseEveryMax)
    }
  }

  if (stopReason === 'time-budget') {
    console.log(`\n达到单轮时长上限（${opts.maxMinutes} 分钟），本轮先停；剩余曲目下一轮继续。`)
  }

  const remaining = pendingTracks(playlist).length
  const after = archivedStats(playlist)
  const elapsed = (Date.now() - startedAt) / 1000
  console.log('\n本轮小结')
  console.log(`  成功 ${state.ok}，不可用 ${state.unavailable}，失败 ${state.errors}，耗时 ${humanDuration(elapsed)}`)
  console.log(`  歌单 ${playlist.length} 首，歌单内已归档 ${after.okInPlaylist} 首，仍待处理 ${remaining} 首${after.removed > 0 ? `；已移出歌单但保留 ${after.removed} 首` : ''}`)
  if (state.brChecked > 0) {
    const ratio = Math.round((state.lowBrTracks / state.brChecked) * 100)
    console.log(`  低码率：${state.lowBrTracks}/${state.brChecked}（${ratio}%）`)
    if (ratio > 30) console.warn('  ! 低码率占比超过 30%，Cookie 可能失去会员权益，检查 admin/personal')
  }
  if (state.failedIds.length > 0) console.log(`  失败 id：${state.failedIds.slice(0, 20).join(', ')}${state.failedIds.length > 20 ? ' …' : ''}`)

  log('run-end', {
    ok: state.ok,
    unavailable: state.unavailable,
    errors: state.errors,
    remaining,
    elapsedSec: Math.round(elapsed),
    stopReason,
  })

  return state.errors > 0 ? 2 : 0
}

let exitCode = 3
try {
  exitCode = await main()
} catch (err) {
  if (err instanceof AbortRun) {
    console.error(`\n中止：${err.reason}${err.hint ? `\n处理建议：${err.hint}` : ''}`)
    rollbackUnavailable()
    saveManifestSync()
    exitCode = 3
  } else {
    console.error(`\n执行失败：${err?.stack || err}`)
    exitCode = 3
  }
} finally {
  if (!opts.dryRun) saveManifestSync()
  await releaseLock()
}

process.exit(exitCode)
