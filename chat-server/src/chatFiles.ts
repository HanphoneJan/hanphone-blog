import crypto from 'crypto';
import fs from 'fs';
import fsp from 'fs/promises';
import path from 'path';
import { fileURLToPath } from 'url';
import sharp from 'sharp';
import { PostgresService } from './postgresService.js';
import { ChatFileRecord, FileMessageMeta } from './types.js';
import {
  detectImageMime,
  filePlaceholder,
  MAX_FILE_SIZE,
  sanitizeFileName,
  UNBOUND_FILE_TTL_HOURS,
} from './fileUtils.js';

const moduleDir = path.dirname(fileURLToPath(import.meta.url));

/** 附件根目录：生产建议通过 CHAT_UPLOAD_DIR 指到持久化目录（如 /home/hanphone/server_file/chat-uploads） */
export const UPLOAD_ROOT = process.env.CHAT_UPLOAD_DIR
  ? path.resolve(process.env.CHAT_UPLOAD_DIR)
  : path.resolve(moduleDir, '..', 'uploads');
export const ORIGINALS_DIR = path.join(UPLOAD_ROOT, 'originals');
export const PREVIEWS_DIR = path.join(UPLOAD_ROOT, 'previews');
export const TEMP_DIR = path.join(UPLOAD_ROOT, 'tmp');

export const MAX_IMAGE_EDGE = 1600;
export const PREVIEW_QUALITY = 82;

export class UploadValidationError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'UploadValidationError';
  }
}

export function ensureUploadDirs(): void {
  for (const dir of [UPLOAD_ROOT, ORIGINALS_DIR, PREVIEWS_DIR, TEMP_DIR]) {
    fs.mkdirSync(dir, { recursive: true });
  }
}

export function newFileId(): string {
  return crypto.randomUUID();
}

export function formatFileMeta(record: ChatFileRecord): FileMessageMeta {
  const meta: FileMessageMeta = {
    fileId: record.id,
    name: record.originalName,
    size: record.size,
    mime: record.mime,
    image: record.isImage,
  };
  if (record.width !== null) meta.width = record.width;
  if (record.height !== null) meta.height = record.height;
  return meta;
}

export function placeholderForFile(record: Pick<ChatFileRecord, 'isImage' | 'originalName'>): string {
  return filePlaceholder(record.isImage, record.originalName);
}

async function unlinkQuiet(filePath: string): Promise<void> {
  try {
    await fsp.unlink(filePath);
  } catch (error: any) {
    if (error?.code !== 'ENOENT') {
      console.warn(`[ChatFiles] 删除文件失败 ${filePath}:`, error?.message || error);
    }
  }
}

async function moveFile(src: string, dest: string): Promise<void> {
  try {
    await fsp.rename(src, dest);
  } catch (error: any) {
    if (error?.code !== 'EXDEV') throw error;
    await fsp.copyFile(src, dest);
    await unlinkQuiet(src);
  }
}

async function readHeader(bufPath: string, length = 32): Promise<Buffer> {
  const handle = await fsp.open(bufPath, 'r');
  try {
    const buf = Buffer.alloc(length);
    const { bytesRead } = await handle.read(buf, 0, length, 0);
    return buf.subarray(0, bytesRead);
  } finally {
    await handle.close();
  }
}

function imageDimensions(metadata: sharp.Metadata): { width: number; height: number } {
  let width = metadata.width ?? 0;
  let height = metadata.pageHeight ?? metadata.height ?? 0;
  const orientation = metadata.orientation ?? 1;
  if (orientation >= 5 && orientation <= 8) {
    [width, height] = [height, width];
  }
  return { width, height };
}

/** 校验上传文件、生成图片预览并落盘，返回不可变的文件记录；失败时清理临时文件 */
export async function storeUploadedFile(input: {
  id: string;
  tmpPath: string;
  originalName: string;
  ownerId: number;
  scope: 'private' | 'public';
}): Promise<ChatFileRecord> {
  const { id, tmpPath, ownerId, scope } = input;
  const originalName = sanitizeFileName(input.originalName);

  let size = 0;
  try {
    const stat = await fsp.stat(tmpPath);
    size = stat.size;
  } catch {
    throw new UploadValidationError('文件不存在');
  }
  if (!Number.isFinite(size) || size <= 0) {
    await unlinkQuiet(tmpPath);
    throw new UploadValidationError('文件为空');
  }
  if (size > MAX_FILE_SIZE) {
    await unlinkQuiet(tmpPath);
    throw new UploadValidationError('文件不能超过 20MB');
  }

  let mime = 'application/octet-stream';
  let isImage = false;
  let previewName: string | null = null;
  let width: number | null = null;
  let height: number | null = null;

  let header: Buffer;
  try {
    header = await readHeader(tmpPath);
  } catch {
    await unlinkQuiet(tmpPath);
    throw new UploadValidationError('读取文件失败');
  }

  const detectedImage = detectImageMime(header);
  const originalPath = path.join(ORIGINALS_DIR, id);

  try {
    if (detectedImage) {
      try {
        const metadata = await sharp(tmpPath, { animated: detectedImage === 'image/gif' }).metadata();
        if (!metadata.width || !metadata.height) {
          throw new Error('无法读取图片尺寸');
        }
        const dims = imageDimensions(metadata);
        if (dims.width <= 0 || dims.height <= 0) throw new Error('图片尺寸无效');

        previewName = `${id}.webp`;
        const previewPath = path.join(PREVIEWS_DIR, previewName);
        await sharp(tmpPath, { animated: detectedImage === 'image/gif' })
          .rotate()
          .resize({ width: MAX_IMAGE_EDGE, height: MAX_IMAGE_EDGE, fit: 'inside', withoutEnlargement: true })
          .webp({ quality: PREVIEW_QUALITY })
          .toFile(previewPath);

        isImage = true;
        mime = detectedImage;
        width = dims.width;
        height = dims.height;
      } catch (error) {
        console.warn('[ChatFiles] 图片处理失败:', error);
        await unlinkQuiet(tmpPath);
        if (previewName) await unlinkQuiet(path.join(PREVIEWS_DIR, previewName));
        throw new UploadValidationError('图片文件无效或已损坏');
      }
    }

    await moveFile(tmpPath, originalPath);

    const record = await PostgresService.createFile({
      id,
      ownerId,
      scope,
      storageName: id,
      previewName,
      originalName,
      mime,
      size,
      width,
      height,
      isImage,
    });
    return record;
  } catch (error) {
    await unlinkQuiet(tmpPath).catch(() => undefined);
    await unlinkQuiet(originalPath).catch(() => undefined);
    if (previewName) await unlinkQuiet(path.join(PREVIEWS_DIR, previewName)).catch(() => undefined);
    throw error;
  }
}

export function fileOriginalPath(record: ChatFileRecord): string {
  // storage_name 由服务端生成；仍做一次 basename 防御，避免任何路径穿越
  return path.join(ORIGINALS_DIR, path.basename(record.storageName));
}

export function filePreviewPath(record: ChatFileRecord): string | null {
  if (!record.previewName) return null;
  return path.join(PREVIEWS_DIR, path.basename(record.previewName));
}

export interface BindableFile {
  record: ChatFileRecord;
  meta: FileMessageMeta;
  placeholder: string;
}

export async function resolveBindableFile(
  fileId: string,
  ownerId: number,
  scope: 'private' | 'public'
): Promise<BindableFile | { error: string }> {
  if (!fileId || typeof fileId !== 'string' || fileId.length > 64) {
    return { error: '附件无效' };
  }
  const record = await PostgresService.getFileById(fileId);
  if (
    !record ||
    record.ownerId !== ownerId ||
    record.scope !== scope ||
    record.messageId !== null ||
    record.messageScope !== null
  ) {
    return { error: '附件不存在或已失效' };
  }
  return {
    record,
    meta: formatFileMeta(record),
    placeholder: placeholderForFile(record),
  };
}

export async function bindFileToMessage(input: {
  attachment: BindableFile;
  messageScope: 'private' | 'public';
  messageId: number;
  peerId?: number | null;
}): Promise<boolean> {
  const { attachment, messageScope, messageId, peerId } = input;
  return PostgresService.bindFileToMessage({
    fileId: attachment.record.id,
    ownerId: attachment.record.ownerId,
    scope: attachment.record.scope,
    messageScope,
    messageId,
    peerId: peerId ?? null,
  });
}

/** 删除附件记录与磁盘文件（消息删除、清洗任务共用） */
export async function deleteFileCompletely(record: ChatFileRecord): Promise<void> {
  try {
    await PostgresService.deleteFileRecord(record.id);
  } catch (error) {
    console.error(`[ChatFiles] 删除附件记录失败 ${record.id}:`, error);
  }
  await unlinkQuiet(fileOriginalPath(record));
  const preview = filePreviewPath(record);
  if (preview) await unlinkQuiet(preview);
}

export async function deleteFileByMessage(messageScope: 'private' | 'public', messageId: number): Promise<void> {
  try {
    const record = await PostgresService.getFileByMessage(messageScope, messageId);
    if (record) await deleteFileCompletely(record);
  } catch (error) {
    console.error(`[ChatFiles] 删除消息附件失败 ${messageScope}/${messageId}:`, error);
  }
}

async function cleanupStaleTempFiles(maxAgeMs = UNBOUND_FILE_TTL_HOURS * 60 * 60 * 1000): Promise<number> {
  let removed = 0;
  try {
    const entries = await fsp.readdir(TEMP_DIR);
    const now = Date.now();
    for (const entry of entries) {
      const fullPath = path.join(TEMP_DIR, entry);
      try {
        const stat = await fsp.stat(fullPath);
        if (stat.isFile() && now - stat.mtimeMs >= maxAgeMs) {
          await unlinkQuiet(fullPath);
          removed += 1;
        }
      } catch {
        // ignore
      }
    }
  } catch (error: any) {
    if (error?.code !== 'ENOENT') console.warn('[ChatFiles] 清理临时上传文件失败:', error);
  }
  return removed;
}

export async function cleanupExpiredUnboundFiles(): Promise<number> {
  let removed = 0;
  try {
    const expired = await PostgresService.getExpiredUnboundFiles(UNBOUND_FILE_TTL_HOURS, 100);
    for (const record of expired) {
      await deleteFileCompletely(record);
      removed += 1;
    }
    if (removed > 0) {
      console.log(`[ChatFiles] 已清理 ${removed} 个超过 ${UNBOUND_FILE_TTL_HOURS} 小时未绑定的附件`);
    }
  } catch (error) {
    console.error('[ChatFiles] 清理未绑定附件失败:', error);
  }
  await cleanupStaleTempFiles();
  return removed;
}

export function startFileCleanupScheduler(): void {
  const timer = setInterval(() => {
    cleanupExpiredUnboundFiles().catch((e) => console.error('[ChatFiles] 定时清理异常:', e));
  }, 60 * 60 * 1000);
  timer.unref?.();
}
