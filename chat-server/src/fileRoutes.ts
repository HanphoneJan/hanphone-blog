import express, { Request, Response } from 'express';
import multer from 'multer';
import fsp from 'fs/promises';
import crypto from 'crypto';
import { authenticateUser, parseBearerToken, resolveUserFromToken } from './authMiddleware.js';
import { PostgresService } from './postgresService.js';
import { ChatFileRecord, User } from './types.js';
import {
  ensureUploadDirs,
  fileOriginalPath,
  filePreviewPath,
  formatFileMeta,
  newFileId,
  storeUploadedFile,
  TEMP_DIR,
  UploadValidationError,
} from './chatFiles.js';
import {
  contentDisposition,
  MAX_FILE_SIZE,
} from './fileUtils.js';
import { uploadQuota } from './uploadQuota.js';

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => {
    try {
      ensureUploadDirs();
      cb(null, TEMP_DIR);
    } catch (error) {
      cb(error as Error, TEMP_DIR);
    }
  },
  filename: (_req, _file, cb) => {
    cb(null, `${Date.now()}-${crypto.randomUUID()}.part`);
  },
});

const upload = multer({
  storage,
  limits: {
    fileSize: MAX_FILE_SIZE,
    files: 1,
    fields: 5,
  },
});

function singleFileUpload(req: Request, res: Response, next: Function) {
  // @types/multer 拉到的 @types/express 版本可能与本项目 express 4 不一致，这里按 express 4 签名显式转型
  const handler = upload.single('file') as unknown as (
    req: Request,
    res: Response,
    cb: (err?: any) => void
  ) => void;
  handler(req, res, (err: any) => {
    if (!err) return next();
    const tmpPath = (req as any).file?.path as string | undefined;
    if (tmpPath) fsp.unlink(tmpPath).catch(() => undefined);
    if (err.code === 'LIMIT_FILE_SIZE') {
      return res.status(413).json({ success: false, message: '文件不能超过 20MB' });
    }
    if (
      err.code === 'LIMIT_UNEXPECTED_FILE' ||
      err.code === 'LIMIT_FILE_COUNT' ||
      err.code === 'LIMIT_FIELD_COUNT'
    ) {
      return res.status(400).json({ success: false, message: '上传参数无效' });
    }
    console.error('[ChatFiles] 上传解析失败:', err);
    return res.status(400).json({ success: false, message: '上传失败' });
  });
}

async function authorizeFileAccess(
  req: Request,
  record: ChatFileRecord
): Promise<{ ok: true; user?: User } | { ok: false; status: number; message: string }> {
  // 公共聊天室附件按公开资源处理（与公共历史无需鉴权一致）
  if (record.scope === 'public') return { ok: true };

  const token = parseBearerToken(req);
  if (!token) return { ok: false, status: 401, message: '缺少认证令牌' };
  const user = await resolveUserFromToken(token);
  if (!user) return { ok: false, status: 401, message: '无效的认证令牌' };

  const uid = Number(user.id);
  if (uid === record.ownerId || (record.peerId !== null && uid === record.peerId)) {
    return { ok: true, user };
  }
  return { ok: false, status: 403, message: '无权访问该附件' };
}

function applyFileCacheHeaders(res: Response, record: ChatFileRecord) {
  if (record.scope === 'public') {
    res.setHeader('Cache-Control', 'public, max-age=604800, immutable');
  } else {
    res.setHeader('Cache-Control', 'private, no-store');
  }
}

function sendFile(res: Response, filePath: string, options: {
  download: boolean;
  fileName: string;
  mime: string;
  sandbox: boolean;
}) {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Content-Disposition', contentDisposition(options.download ? 'attachment' : 'inline', options.fileName));
  res.setHeader('Content-Type', options.mime);
  if (options.sandbox) {
    res.setHeader('Content-Security-Policy', "default-src 'none'; style-src 'unsafe-inline'; sandbox");
  }
  res.sendFile(filePath, (err) => {
    if (err && !res.headersSent) {
      const status = (err as any).status || 404;
      res.status(status).end();
    }
  });
}

export function registerFileRoutes(app: express.Application): void {
  ensureUploadDirs();

  // 上传附件（Bearer + multipart，单文件 ≤20MB）
  app.post(
    '/chat-api/api/files',
    authenticateUser,
    (req: Request, res: Response, next: Function) => {
      const user = (req as any).user as User;
      const quotaError = uploadQuota.check(Number(user.id));
      if (quotaError) {
        return res.status(429).json({ success: false, message: quotaError });
      }
      next();
    },
    singleFileUpload,
    async (req: Request, res: Response) => {
      const user = (req as any).user as User;
      const file = (req as any).file as Express.Multer.File | undefined;

      if (!file) {
        return res.status(400).json({ success: false, message: '请选择要发送的文件' });
      }

      const rawScope = typeof req.body?.scope === 'string' ? req.body.scope.trim() : 'private';
      if (rawScope !== 'private' && rawScope !== 'public') {
        await fsp.unlink(file.path).catch(() => undefined);
        return res.status(400).json({ success: false, message: '无效的附件范围' });
      }

      try {
        const record = await storeUploadedFile({
          id: newFileId(),
          tmpPath: file.path,
          originalName: file.originalname,
          ownerId: Number(user.id),
          scope: rawScope,
        });
        uploadQuota.record(Number(user.id), record.size);
        return res.json({ success: true, file: formatFileMeta(record) });
      } catch (error) {
        if (error instanceof UploadValidationError) {
          return res.status(400).json({ success: false, message: error.message });
        }
        console.error('[ChatFiles] 保存附件失败:', error);
        await fsp.unlink(file.path).catch(() => undefined);
        return res.status(500).json({ success: false, message: '附件保存失败' });
      }
    }
  );

  // 图片预览（规范化后的 webp，最长边 ≤1600，已去 EXIF）
  app.get('/chat-api/api/files/:id/preview', async (req: Request, res: Response) => {
    try {
      const record = await PostgresService.getFileById(req.params.id);
      if (!record || !record.isImage) {
        return res.status(404).json({ success: false, message: '附件不存在' });
      }
      const auth = await authorizeFileAccess(req, record);
      if (!auth.ok) {
        return res.status(auth.status).json({ success: false, message: auth.message });
      }
      const previewPath = filePreviewPath(record);
      if (!previewPath) {
        return res.status(404).json({ success: false, message: '预览不存在' });
      }
      applyFileCacheHeaders(res, record);
      return sendFile(res, previewPath, {
        download: false,
        fileName: `${record.originalName}.webp`,
        mime: 'image/webp',
        sandbox: false,
      });
    } catch (error) {
      console.error('[ChatFiles] 获取图片预览失败:', error);
      return res.status(500).json({ success: false, message: '服务器内部错误' });
    }
  });

  // 下载/查看原文件：位图默认 inline，其余一律强制 attachment 下载
  app.get('/chat-api/api/files/:id', async (req: Request, res: Response) => {
    try {
      const record = await PostgresService.getFileById(req.params.id);
      if (!record) {
        return res.status(404).json({ success: false, message: '附件不存在' });
      }
      const auth = await authorizeFileAccess(req, record);
      if (!auth.ok) {
        return res.status(auth.status).json({ success: false, message: auth.message });
      }

      const wantsDownload = req.query.download === '1';
      const inlineImage = record.isImage && !wantsDownload;
      applyFileCacheHeaders(res, record);
      return sendFile(res, fileOriginalPath(record), {
        download: !inlineImage,
        fileName: record.originalName,
        mime: inlineImage ? record.mime : 'application/octet-stream',
        sandbox: !inlineImage,
      });
    } catch (error) {
      console.error('[ChatFiles] 下载附件失败:', error);
      return res.status(500).json({ success: false, message: '服务器内部错误' });
    }
  });
}
