import test from 'node:test';
import assert from 'node:assert/strict';
import fsp from 'fs/promises';
import os from 'os';
import path from 'path';
import sharp from 'sharp';
import {
  contentDisposition,
  decodeUploadFileName,
  detectImageMime,
  filePlaceholder,
  sanitizeFileName,
} from '../src/fileUtils.ts';
import { UploadQuota } from '../src/uploadQuota.ts';

test('文件头识别：只认位图，SVG/HTML 不算图片', () => {
  assert.equal(detectImageMime(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0])), 'image/png');
  assert.equal(detectImageMime(Buffer.from([0xff, 0xd8, 0xff, 0xe0])), 'image/jpeg');
  assert.equal(detectImageMime(Buffer.from('GIF89a......', 'ascii')), 'image/gif');
  assert.equal(detectImageMime(Buffer.from('RIFF\x00\x00\x00\x00WEBPVP8 ', 'latin1')), 'image/webp');
  assert.equal(detectImageMime(Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"></svg>')), null);
  assert.equal(detectImageMime(Buffer.from('<html><script>alert(1)</script></html>')), null);
  assert.equal(detectImageMime(Buffer.from('%PDF-1.7')), null);
});

test('上传文件名：还原 latin1 乱码中文并过滤路径/控制字符', () => {
  const mojibake = Buffer.from('测试报告.pdf', 'utf8').toString('latin1');
  assert.equal(decodeUploadFileName(mojibake), '测试报告.pdf');
  assert.equal(decodeUploadFileName('已经正确.pdf'), '已经正确.pdf');
  assert.equal(sanitizeFileName('../../etc/passwd'), 'passwd');
  assert.equal(sanitizeFileName('a\r\nb<c>:"|?*.txt'), 'ab_c______.txt');
  assert.equal(sanitizeFileName(''), 'file');
  const longName = `${'a'.repeat(300)}.png`;
  const safe = sanitizeFileName(longName);
  assert.ok(Array.from(safe).length <= 255);
  assert.ok(safe.endsWith('.png'));
});

test('占位文本与 Content-Disposition', () => {
  assert.equal(filePlaceholder(true, 'a.png'), '[图片]');
  assert.equal(filePlaceholder(false, 'report.pdf'), '[文件] report.pdf');
  const header = contentDisposition('attachment', '报告.pdf');
  assert.ok(header.startsWith('attachment;'));
  assert.ok(header.includes("filename*=UTF-8''%E6%8A%A5%E5%91%8A.pdf"));
  const inlineHeader = contentDisposition('inline', 'pic.png');
  assert.ok(inlineHeader.startsWith('inline;'));
});

test('上传配额：每小时次数、每日字节与窗口滑动', () => {
  const quota = new UploadQuota();
  const t0 = 1_000_000;
  for (let i = 0; i < 30; i++) {
    assert.equal(quota.check(1, t0 + i), null);
    quota.record(1, 1024, t0 + i);
  }
  assert.match(quota.check(1, t0 + 40) || '', /频繁/);
  // 另一个用户不受影响
  assert.equal(quota.check(2, t0 + 40), null);
  // 超过 1 小时窗口后恢复
  assert.equal(quota.check(1, t0 + 60 * 60 * 1000 + 100), null);

  const bigQuota = new UploadQuota();
  bigQuota.record(3, 200 * 1024 * 1024, t0);
  assert.match(bigQuota.check(3, t0 + 1000) || '', /容量/);
  assert.equal(bigQuota.check(3, t0 + 24 * 60 * 60 * 1000 + 1000), null);
});

test('附件处理与绑定校验（临时目录 + mock DB）', async () => {
  const uploadRoot = await fsp.mkdtemp(path.join(os.tmpdir(), 'chat-files-test-'));
  process.env.CHAT_UPLOAD_DIR = uploadRoot;
  const chatFiles = await import('../src/chatFiles.ts');
  const { PostgresService } = await import('../src/postgresService.ts');

  const files = new Map<string, any>();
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

  try {
    chatFiles.ensureUploadDirs();
    // 图片：生成预览、记录尺寸、图片标记
    const tmpImage = path.join(chatFiles.TEMP_DIR, 'image.part');
    await sharp({ create: { width: 2400, height: 1200, channels: 4, background: { r: 200, g: 100, b: 50, alpha: 1 } } })
      .jpeg()
      .toFile(tmpImage);
    const imageRecord = await chatFiles.storeUploadedFile({
      id: 'img-1',
      tmpPath: tmpImage,
      originalName: '照片 1.jpg',
      ownerId: 42,
      scope: 'private',
    });
    assert.equal(imageRecord.isImage, true);
    assert.equal(imageRecord.mime, 'image/jpeg');
    assert.equal(imageRecord.originalName, '照片 1.jpg');
    assert.equal(imageRecord.width, 2400);
    assert.equal(imageRecord.height, 1200);
    assert.ok(imageRecord.previewName);
    assert.ok((await fsp.stat(path.join(chatFiles.PREVIEWS_DIR, imageRecord.previewName!))).size > 0);
    assert.ok((await fsp.stat(path.join(chatFiles.ORIGINALS_DIR, imageRecord.storageName))).size > 0);

    // 非图片：原样保存，不生成预览
    const tmpFile = path.join(chatFiles.TEMP_DIR, 'doc.part');
    await fsp.writeFile(tmpFile, Buffer.from('hello attachment'));
    const fileRecord = await chatFiles.storeUploadedFile({
      id: 'file-1',
      tmpPath: tmpFile,
      originalName: '../../report.pdf',
      ownerId: 42,
      scope: 'private',
    });
    assert.equal(fileRecord.isImage, false);
    assert.equal(fileRecord.mime, 'application/octet-stream');
    assert.equal(fileRecord.originalName, 'report.pdf');
    assert.equal(fileRecord.previewName, null);
    assert.equal(fileRecord.size, Buffer.byteLength('hello attachment'));

    // 绑定校验：只有上传者 + 匹配 scope + 未绑定可绑定
    const ok = await chatFiles.resolveBindableFile('img-1', 42, 'private');
    assert.ok(!('error' in ok));
    if (!('error' in ok)) {
      assert.equal(ok.placeholder, '[图片]');
      assert.equal(ok.meta.width, 2400);
    }
    const wrongOwner = await chatFiles.resolveBindableFile('img-1', 99, 'private');
    assert.ok('error' in wrongOwner);
    const wrongScope = await chatFiles.resolveBindableFile('img-1', 42, 'public');
    assert.ok('error' in wrongScope);
    files.get('img-1').messageId = 5;
    files.get('img-1').messageScope = 'private';
    const alreadyBound = await chatFiles.resolveBindableFile('img-1', 42, 'private');
    assert.ok('error' in alreadyBound);
  } finally {
    await fsp.rm(uploadRoot, { recursive: true, force: true });
  }
});
