import test from 'node:test';
import assert from 'node:assert/strict';
import fsp from 'fs/promises';
import os from 'os';
import path from 'path';
import sharp from 'sharp';

process.env.JWT_SECRET = process.env.JWT_SECRET || 'test-secret-for-chat-files';
const uploadRoot = await fsp.mkdtemp(path.join(os.tmpdir(), 'chat-file-routes-test-'));
process.env.CHAT_UPLOAD_DIR = uploadRoot;

const express = (await import('express')).default;
const { AuthService } = await import('../src/authService.ts');
const { PostgresService } = await import('../src/postgresService.ts');
const { registerFileRoutes } = await import('../src/fileRoutes.ts');

type Stored = any;
const files = new Map<string, Stored>();

(AuthService as any).verifyTokenStrict = async (token: string) => {
  if (token === 'token-user') return { userId: '42', userType: '0' };
  if (token === 'token-admin') return { userId: '1000', userType: '1' };
  if (token === 'token-other') return { userId: '99', userType: '0' };
  return null;
};
(PostgresService as any).getUserById = async (id: number) => ({
  id,
  username: `u${id}`,
  nickname: `u${id}`,
  email: '',
  avatar: '',
  type: id === 1000 ? '1' : '0',
  createTime: '',
  updateTime: '',
  password: '',
  lastLoginTime: '',
  loginProvince: '',
  loginCity: '',
  loginLat: 0,
  loginLng: 0,
  isOnline: true,
});
(PostgresService as any).createFile = async (input: any) => {
  const record = {
    id: input.id,
    ownerId: input.ownerId,
    scope: input.scope,
    peerId: null,
    storageName: input.storageName,
    previewName: input.previewName ?? null,
    originalName: input.originalName,
    mime: input.mime,
    size: input.size,
    width: input.width ?? null,
    height: input.height ?? null,
    isImage: input.isImage,
    messageScope: null,
    messageId: null,
    createdAt: new Date(),
  };
  files.set(record.id, record);
  return record;
};
(PostgresService as any).getFileById = async (id: string) => files.get(id) ?? null;
(PostgresService as any).bindFileToMessage = async (input: any) => {
  const record = files.get(input.fileId);
  if (!record || record.ownerId !== input.ownerId || record.scope !== input.scope || record.messageId !== null) {
    return false;
  }
  record.messageScope = input.messageScope;
  record.messageId = input.messageId;
  record.peerId = input.peerId ?? null;
  return true;
};
(PostgresService as any).deleteFileRecord = async (id: string) => {
  const record = files.get(id) ?? null;
  if (record) files.delete(id);
  return record;
};
(PostgresService as any).getExpiredUnboundFiles = async () => [];

const app = express();
app.use(express.json());
registerFileRoutes(app);
const server = await new Promise<any>((resolve) => {
  const s = app.listen(0, '127.0.0.1', () => resolve(s));
});
const base = `http://127.0.0.1:${(server.address() as any).port}`;

async function uploadFile(input: {
  buffer: Buffer;
  fileName: string;
  scope?: string;
  token?: string;
}) {
  const form = new FormData();
  if (input.scope) form.append('scope', input.scope);
  form.append('file', new Blob([input.buffer]), input.fileName);
  const headers: Record<string, string> = {};
  if (input.token) headers.Authorization = `Bearer ${input.token}`;
  const response = await fetch(`${base}/chat-api/api/files`, { method: 'POST', body: form, headers });
  const data: any = await response.json().catch(() => ({}));
  return { response, data };
}

test.after(async () => {
  await new Promise<void>((resolve) => server.close(() => resolve()));
  await fsp.rm(uploadRoot, { recursive: true, force: true });
});

test('上传鉴权：无 token 401，非法 scope 400', async () => {
  const png = await sharp({ create: { width: 10, height: 10, channels: 4, background: { r: 1, g: 2, b: 3, alpha: 1 } } }).png().toBuffer();
  const noAuth = await uploadFile({ buffer: png, fileName: 'a.png' });
  assert.equal(noAuth.response.status, 401);
  assert.equal(noAuth.data.success, false);

  const badScope = await uploadFile({ buffer: png, fileName: 'a.png', token: 'token-user', scope: 'world' });
  assert.equal(badScope.response.status, 400);
});

test('私信图片：上传 → 所有者预览/查看 → 绑定后对方可看 → 非会话成员 403 → 强制下载头', async () => {
  const png = await sharp({ create: { width: 3200, height: 1600, channels: 4, background: { r: 10, g: 20, b: 30, alpha: 1 } } })
    .png()
    .toBuffer();
  const uploaded = await uploadFile({ buffer: png, fileName: '测试图片.png', token: 'token-user', scope: 'private' });
  assert.equal(uploaded.response.status, 200);
  assert.equal(uploaded.data.success, true);
  assert.equal(uploaded.data.file.name, '测试图片.png');
  assert.equal(uploaded.data.file.image, true);
  assert.equal(uploaded.data.file.width, 3200);
  assert.equal(uploaded.data.file.height, 1600);
  assert.equal(uploaded.data.file.mime, 'image/png');
  assert.equal(uploaded.data.file.size, png.length);
  const fileId = uploaded.data.file.fileId as string;

  // 未登录/其他用户不可访问私信附件
  assert.equal((await fetch(`${base}/chat-api/api/files/${fileId}`)).status, 401);
  assert.equal((await fetch(`${base}/chat-api/api/files/${fileId}`, { headers: { Authorization: 'Bearer token-other' } })).status, 403);
  assert.equal((await fetch(`${base}/chat-api/api/files/${fileId}/preview`, { headers: { Authorization: 'Bearer token-other' } })).status, 403);

  // 所有者可看预览（webp）
  const preview = await fetch(`${base}/chat-api/api/files/${fileId}/preview`, {
    headers: { Authorization: 'Bearer token-user' },
  });
  assert.equal(preview.status, 200);
  assert.equal(preview.headers.get('content-type'), 'image/webp');
  assert.equal(preview.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(preview.headers.get('cache-control'), 'private, no-store');
  assert.ok((await preview.arrayBuffer()).byteLength > 0);

  // 所有者看原图：位图默认 inline，图片类型来自文件头
  const original = await fetch(`${base}/chat-api/api/files/${fileId}`, {
    headers: { Authorization: 'Bearer token-user' },
  });
  assert.equal(original.status, 200);
  assert.equal(original.headers.get('content-type'), 'image/png');
  assert.ok((original.headers.get('content-disposition') || '').startsWith('inline;'));

  // 绑定到私信（对方=管理员 1000）后，对方可以访问
  const record = files.get(fileId);
  const bound = await PostgresService.bindFileToMessage({
    fileId,
    ownerId: record.ownerId,
    scope: 'private',
    messageScope: 'private',
    messageId: 123,
    peerId: 1000,
  });
  assert.equal(bound, true);
  const peerRes = await fetch(`${base}/chat-api/api/files/${fileId}/preview`, {
    headers: { Authorization: 'Bearer token-admin' },
  });
  assert.equal(peerRes.status, 200);
  // 其他用户仍然不可访问
  assert.equal((await fetch(`${base}/chat-api/api/files/${fileId}/preview`, { headers: { Authorization: 'Bearer token-other' } })).status, 403);

  // ?download=1 强制 attachment + octet-stream
  const download = await fetch(`${base}/chat-api/api/files/${fileId}?download=1`, {
    headers: { Authorization: 'Bearer token-user' },
  });
  assert.equal(download.status, 200);
  assert.equal(download.headers.get('content-type'), 'application/octet-stream');
  assert.ok((download.headers.get('content-disposition') || '').startsWith('attachment;'));
  assert.ok((download.headers.get('content-security-policy') || '').includes('sandbox'));
});

test('非位图（SVG/HTML）一律当作普通文件：无预览，强制下载并带 sandbox CSP', async () => {
  const svg = Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>');
  const uploaded = await uploadFile({ buffer: svg, fileName: 'evil<name>.svg', token: 'token-user', scope: 'private' });
  assert.equal(uploaded.response.status, 200);
  assert.equal(uploaded.data.file.image, false);
  assert.equal(uploaded.data.file.mime, 'application/octet-stream');
  assert.equal(uploaded.data.file.name, 'evil_name_.svg');
  const fileId = uploaded.data.file.fileId as string;

  const preview = await fetch(`${base}/chat-api/api/files/${fileId}/preview`, {
    headers: { Authorization: 'Bearer token-user' },
  });
  assert.equal(preview.status, 404);

  const original = await fetch(`${base}/chat-api/api/files/${fileId}`, {
    headers: { Authorization: 'Bearer token-user' },
  });
  assert.equal(original.status, 200);
  assert.equal(original.headers.get('content-type'), 'application/octet-stream');
  assert.ok((original.headers.get('content-disposition') || '').startsWith('attachment;'));
  assert.ok((original.headers.get('content-security-policy') || '').includes('sandbox'));
});

test('公共聊天室附件：匿名可读取，公开缓存', async () => {
  const uploaded = await uploadFile({
    buffer: Buffer.from('public note'),
    fileName: 'note.txt',
    token: 'token-user',
    scope: 'public',
  });
  assert.equal(uploaded.response.status, 200);
  const fileId = uploaded.data.file.fileId as string;
  const res = await fetch(`${base}/chat-api/api/files/${fileId}`);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('cache-control'), 'public, max-age=604800, immutable');
  assert.equal(res.headers.get('content-type'), 'application/octet-stream');
  assert.ok((res.headers.get('content-disposition') || '').startsWith('attachment;'));
});

test('缺文件返回 400；超过 20MB 返回 413', async () => {
  const emptyForm = new FormData();
  const empty = await fetch(`${base}/chat-api/api/files`, {
    method: 'POST',
    headers: { Authorization: 'Bearer token-user' },
    body: emptyForm,
  });
  assert.equal(empty.status, 400);

  // 21MB 普通文件（不触发图片处理，仅验证 multer 大小上限）
  const big = Buffer.alloc(21 * 1024 * 1024, 1);
  const tooBig = await uploadFile({ buffer: big, fileName: 'big.bin', token: 'token-user' });
  assert.equal(tooBig.response.status, 413);
  assert.equal(tooBig.data.success, false);
});
