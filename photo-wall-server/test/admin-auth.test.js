/**
 * 鉴权回归测试（2026-12 安全评估 C-01 / M-06）
 *
 * 这一组用例专门盯住"管理员路由被大小写绕过"和"身份从请求头伪造"两个历史漏洞。
 * 只测拒绝路径：请求在鉴权层就被拦下，不会触达数据库，所以本地无 PG 也能跑。
 *
 *   cd photo-wall-server && pnpm test
 */
const test = require('node:test');
const assert = require('node:assert');

process.env.NODE_ENV = 'test';
process.env.SECRET_KEY = process.env.SECRET_KEY || 'photo-wall-test-secret-0123456789abcdef';
process.env.SESSION_SECRET = process.env.SESSION_SECRET || 'photo-wall-test-session-secret';

const app = require('../app');

let server;
let base;

test.before(async () => {
  server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

test.after(() => server.close());

const post = (path, body, headers = {}) =>
  fetch(base + path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body: JSON.stringify(body || {}),
  });

test('管理员路由：正常大小写无 token 被拦截', async () => {
  const res = await fetch(base + '/admin/getAdminTag');
  assert.strictEqual(res.status, 401);
});

test('管理员路由：/Admin/ 大小写变体也必须被拦截（C-01）', async () => {
  const res = await fetch(base + '/Admin/getAdminTag');
  assert.strictEqual(res.status, 401);
});

test('管理员路由：全大写与重复斜杠变体也必须被拦截（C-01）', async () => {
  for (const path of ['/ADMIN/getAdminTag', '//admin/getAdminTag', '/admin']) {
    const res = await fetch(base + path);
    assert.notStrictEqual(res.status, 200, `${path} 不应返回 200`);
    assert.ok(res.status === 401 || res.status === 404, `${path} 返回 ${res.status}`);
  }
});

test('管理员写接口：/Admin/deleteUser 大小写变体不可达（C-01）', async () => {
  const res = await post('/Admin/deleteUser', {});
  assert.strictEqual(res.status, 401);
});

test('照片上传：匿名不可写（M-06）', async () => {
  const res = await post('/upload', { urls: ['https://example.com/a.jpg'], author: 'x', userId: 1 });
  assert.strictEqual(res.status, 401);
});

test('点赞：匿名不可写，且不再信任 x-user-id 请求头（M-06）', async () => {
  const res = await post('/likes', { id: 1 }, { 'x-user-id': '1000' });
  assert.strictEqual(res.status, 401);
});

test('点赞：伪造 B 头无效，仍为 401（M-06）', async () => {
  const res = await post('/likes', { id: 1 }, { 'X-User-Id': '1', Authorization: 'Bearer not-a-token' });
  assert.strictEqual(res.status, 401);
});
