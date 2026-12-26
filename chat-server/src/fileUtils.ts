import path from 'path';
import type { FileMessageMeta } from './types.js';

export type { FileMessageMeta };

export const MAX_FILE_SIZE = 20 * 1024 * 1024;
export const MAX_FILE_NAME_LENGTH = 255;
export const UNBOUND_FILE_TTL_HOURS = 24;

const IMAGE_SIGNATURES: Array<{ mime: string; test: (buf: Buffer) => boolean }> = [
  {
    mime: 'image/png',
    test: (buf) =>
      buf.length >= 8 &&
      buf[0] === 0x89 &&
      buf[1] === 0x50 &&
      buf[2] === 0x4e &&
      buf[3] === 0x47 &&
      buf[4] === 0x0d &&
      buf[5] === 0x0a &&
      buf[6] === 0x1a &&
      buf[7] === 0x0a,
  },
  {
    mime: 'image/jpeg',
    test: (buf) => buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff,
  },
  {
    mime: 'image/gif',
    test: (buf) => {
      if (buf.length < 6) return false;
      const head = buf.subarray(0, 6).toString('ascii');
      return head === 'GIF87a' || head === 'GIF89a';
    },
  },
  {
    mime: 'image/webp',
    test: (buf) =>
      buf.length >= 12 &&
      buf.subarray(0, 4).toString('ascii') === 'RIFF' &&
      buf.subarray(8, 12).toString('ascii') === 'WEBP',
  },
];

/** 只根据文件头识别「可以安全内联预览」的位图；SVG/HTML 等一律不算图片 */
export function detectImageMime(buf: Buffer): string | null {
  for (const sig of IMAGE_SIGNATURES) {
    if (sig.test(buf)) return sig.mime;
  }
  return null;
}

/**
 * multer/busboy 默认按 latin1 解码 multipart filename；中文名会变乱码。
 * 仅当字符串里全是 latin1 范围内的字符时尝试按 UTF-8 还原，避免破坏已经正确的 Unicode 文件名。
 */
export function decodeUploadFileName(raw: string): string {
  if (!raw) return 'file';
  if (!/[\u0080-\u00ff]/.test(raw)) return raw;
  try {
    const decoded = Buffer.from(raw, 'latin1').toString('utf8');
    if (decoded && !decoded.includes('\ufffd')) return decoded;
  } catch {
    // ignore
  }
  return raw;
}

/** 展示用文件名：去控制字符、路径分隔符，保留中文，限制长度（保留扩展名） */
export function sanitizeFileName(rawName: string): string {
  const decoded = decodeUploadFileName(rawName);
  const base = decoded.replace(/\\/g, '/').split('/').pop() || 'file';
  let cleaned = Array.from(base)
    .filter((ch) => {
      const code = ch.codePointAt(0) ?? 0;
      return code >= 0x20 && code !== 0x7f;
    })
    .join('')
    .trim();
  // Windows 不允许的字符在展示名里替换掉
  cleaned = cleaned.replace(/[<>:"|?*]/g, '_');
  if (!cleaned) cleaned = 'file';

  if (Array.from(cleaned).length > MAX_FILE_NAME_LENGTH) {
    const ext = path.extname(cleaned);
    const maxBase = Math.max(1, MAX_FILE_NAME_LENGTH - Array.from(ext).length);
    const baseChars = Array.from(path.basename(cleaned, ext)).slice(0, maxBase);
    cleaned = baseChars.join('') + ext;
  }
  return cleaned || 'file';
}

export function filePlaceholder(isImage: boolean, name: string): string {
  return isImage ? '[图片]' : `[文件] ${name}`;
}

export function contentDisposition(type: 'inline' | 'attachment', fileName: string): string {
  const asciiFallback =
    fileName
      .replace(/[^\x20-\x7e]/g, '_')
      .replace(/["\\]/g, '_')
      .slice(0, 120) || 'file';
  const encoded = encodeURIComponent(fileName).replace(
    /['()*]/g,
    (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`
  );
  return `${type}; filename="${asciiFallback}"; filename*=UTF-8''${encoded}`;
}


