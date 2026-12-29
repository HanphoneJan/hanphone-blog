/**
 * 文库服务端渲染单元测试
 * 运行：cd admin-file && node --test test/doc-render.test.js
 */

const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");
const fs = require("fs/promises");
const os = require("os");

const {
  renderDocument,
  sanitizeRenderedHtml,
  rewriteUrl,
  stripFrontmatter,
  clearRenderCache,
} = require("../lib/doc-render");

test("stripFrontmatter 去掉顶部 --- 块", () => {
  const input = "---\ntitle: x\n---\n# 标题\n正文";
  assert.equal(stripFrontmatter(input), "# 标题\n正文");
  assert.equal(stripFrontmatter("# 无 frontmatter"), "# 无 frontmatter");
});

test("rewriteUrl 处理相对地址并拒绝危险协议", () => {
  const base = "https://file.hanphone.cn/blog/docs/sub/";
  assert.equal(rewriteUrl("img/a.png", base), "https://file.hanphone.cn/blog/docs/sub/img/a.png");
  assert.equal(rewriteUrl("/x.png", base), "https://file.hanphone.cn/x.png");
  assert.equal(rewriteUrl("https://example.com/a", base), "https://example.com/a");
  assert.equal(rewriteUrl("#anchor", base), "#anchor");
  assert.equal(rewriteUrl("javascript:alert(1)", base), null);
  assert.equal(rewriteUrl("data:text/html,<script>", base), null);
  assert.equal(
    rewriteUrl("data:image/png;base64,AAAA", base, { image: true }),
    "data:image/png;base64,AAAA"
  );
});

test("sanitizeRenderedHtml 清洗脚本/事件/外链并补全相对地址", () => {
  const dirty = `
    <h2 onclick="alert(1)">标题</h2>
    <script>alert(1)</script>
    <p style="color: #333; position: fixed">正文 <a href="https://example.com">外链</a>
    <a href="javascript:alert(1)">坏链</a></p>
    <img src="images/a.png" onerror="alert(1)" />
    <iframe src="https://evil.example"></iframe>
  `;
  const clean = sanitizeRenderedHtml(dirty, "https://file.hanphone.cn/blog/docs/子目录/");
  assert.ok(!clean.includes("<script"));
  assert.ok(!clean.includes("onclick"));
  assert.ok(!clean.includes("onerror"));
  assert.ok(!clean.includes("<iframe"));
  assert.ok(!clean.includes("javascript:"));
  assert.ok(!clean.includes("position: fixed"));
  assert.ok(clean.includes('href="https://example.com"'));
  assert.ok(clean.includes('rel="noopener noreferrer nofollow"'));
  assert.ok(
    clean.includes(
      'src="https://file.hanphone.cn/blog/docs/%E5%AD%90%E7%9B%AE%E5%BD%95/images/a.png"'
    )
  );
  assert.ok(clean.includes("color:#333") || clean.includes("color: #333"));
});

test("renderDocument 渲染 md/html 并缓存，文件变更后失效", async (t) => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), "doc-render-"));
  t.after(async () => {
    await fs.rm(dir, { recursive: true, force: true });
    clearRenderCache();
  });

  const mdPath = path.join(dir, "a.md");
  await fs.writeFile(mdPath, "---\ntitle: t\n---\n# 标题\n\n![图](pic.png)\n", "utf8");
  const first = await renderDocument({
    relPath: "blog/docs/demo/a.md",
    absPath: mdPath,
    publicBaseUrl: "https://file.hanphone.cn",
  });
  assert.equal(first.type, "md");
  assert.ok(first.html.includes("<h1"));
  assert.ok(first.html.includes('src="https://file.hanphone.cn/blog/docs/demo/pic.png"'));
  assert.match(first.version, /^\d+-\d+$/);

  const cached = await renderDocument({
    relPath: "blog/docs/demo/a.md",
    absPath: mdPath,
    publicBaseUrl: "https://file.hanphone.cn",
  });
  assert.equal(cached.html, first.html);

  // 修改文件后版本变化，重新渲染
  await new Promise((resolve) => setTimeout(resolve, 20));
  await fs.writeFile(mdPath, "# 新标题\n", "utf8");
  const second = await renderDocument({
    relPath: "blog/docs/demo/a.md",
    absPath: mdPath,
    publicBaseUrl: "https://file.hanphone.cn",
  });
  assert.notEqual(second.version, first.version);
  assert.ok(second.html.includes("新标题"));

  const htmlPath = path.join(dir, "b.html");
  await fs.writeFile(htmlPath, "<h1>页面</h1><script>bad()</script>", "utf8");
  const html = await renderDocument({
    relPath: "blog/docs/demo/b.html",
    absPath: htmlPath,
    publicBaseUrl: "https://file.hanphone.cn",
  });
  assert.equal(html.type, "html");
  assert.ok(!html.html.includes("script"));
});

test("renderDocument 对不支持的扩展名返回 415", async (t) => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), "doc-render-"));
  t.after(() => fs.rm(dir, { recursive: true, force: true }));
  const file = path.join(dir, "x.exe");
  await fs.writeFile(file, "x");
  await assert.rejects(
    renderDocument({ relPath: "blog/docs/x.exe", absPath: file }),
    (err) => err.statusCode === 415
  );
});
