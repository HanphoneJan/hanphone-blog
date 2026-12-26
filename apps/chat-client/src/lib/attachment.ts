import { fetchChatFileBlob } from '../utils/authService';

export const MAX_UPLOAD_SIZE = 20 * 1024 * 1024;

export function formatFileSize(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes < 0) return '';
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(bytes < 10 * 1024 ? 1 : 0)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB`;
}

export type FileCategory = 'archive' | 'document' | 'image' | 'file';

const ARCHIVE_EXT = /\.(zip|rar|7z|tar|gz|tgz|bz2|xz)$/i;
const DOCUMENT_EXT = /\.(pdf|doc|docx|xls|xlsx|ppt|pptx|txt|md|csv|json|xml|html?|epub)$/i;
const IMAGE_EXT = /\.(png|jpe?g|gif|webp|bmp|avif|heic)$/i;

export function getFileCategory(name: string): FileCategory {
  if (ARCHIVE_EXT.test(name)) return 'archive';
  if (DOCUMENT_EXT.test(name)) return 'document';
  if (IMAGE_EXT.test(name)) return 'image';
  return 'file';
}

// 会话内图片预览缓存：同一 fileId 只拉一次（带 Authorization 的 blob 转 object URL）
const previewCache = new Map<string, Promise<string>>();

export function loadPreviewUrl(fileId: string, token: string | null): Promise<string> {
  const cached = previewCache.get(fileId);
  if (cached) return cached;
  const pending = fetchChatFileBlob(fileId, token, 'preview')
    .then((blob) => URL.createObjectURL(blob))
    .catch((error) => {
      previewCache.delete(fileId);
      throw error;
    });
  previewCache.set(fileId, pending);
  return pending;
}

export function clearPreviewCache(): void {
  previewCache.clear();
}

export function triggerBlobDownload(blob: Blob, fileName: string): void {
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = fileName || 'file';
  anchor.rel = 'noopener';
  anchor.style.display = 'none';
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 30_000);
}

export async function downloadAttachment(
  fileId: string,
  token: string | null,
  fileName: string
): Promise<void> {
  const blob = await fetchChatFileBlob(fileId, token, 'original', true);
  triggerBlobDownload(blob, fileName);
}
