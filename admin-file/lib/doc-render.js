/**
 * 文库文档服务端渲染：docx / md / html → 清洗后的 HTML。
 *
 * 统一在三端（Web / Android / Flutter）之外的唯一渲染点，避免每个客户端各带一套
 * 解析器导致排版不一致；转换结果按文件 mtime+size 缓存，文件未变不重复解析。
 */

const fs = require("fs").promises;
const path = require("path");
const sanitizeHtml = require("sanitize-html");
const mammoth = require("mammoth");
const { marked } = require("marked");
const { encodeUrlPath } = require("./paths");
const { getPublicFileBaseUrl } = require("./public-url");

const RENDERABLE_EXTENSIONS = new Set([".docx", ".md", ".markdown", ".html", ".htm"]);

const ALLOWED_TAGS = [
  "h1", "h2", "h3", "h4", "h5", "h6",
  "p", "br", "hr", "blockquote", "pre", "code",
  "strong", "b", "em", "i", "u", "s", "del", "ins", "mark", "sub", "sup", "small",
  "ul", "ol", "li", "dl", "dt", "dd",
  "table", "thead", "tbody", "tfoot", "tr", "th", "td", "caption", "colgroup", "col",
  "a", "img", "figure", "figcaption",
  "div", "span", "section", "article", "header", "footer", "aside", "main",
  "details", "summary", "time", "abbr", "cite", "q", "kbd", "samp", "var",
];

const ALLOWED_ATTRIBUTES = {
  "*": ["class", "id", "title", "lang", "dir", "style"],
  a: ["href", "name", "target", "rel"],
  img: ["src", "alt", "width", "height", "loading"],
  td: ["colspan", "rowspan", "align", "valign"],
  th: ["colspan", "rowspan", "align", "valign", "scope"],
  table: ["border", "cellpadding", "cellspacing"],
  col: ["span", "width"],
  colgroup: ["span"],
  ol: ["start", "type"],
  li: ["value"],
};

const ALLOWED_STYLES = {
  "*": {
    color: [/^#[0-9a-f]{3,8}$/i, /^rgba?\([\d\s.,%]+\)$/i, /^[a-z-]+$/i],
    "background-color": [/^#[0-9a-f]{3,8}$/i, /^rgba?\([\d\s.,%]+\)$/i, /^[a-z-]+$/i],
    "font-weight": [/^(normal|bold|bolder|lighter|[1-9]00)$/i],
    "font-style": [/^(normal|italic|oblique)$/i],
    "text-align": [/^(left|right|center|justify)$/i],
    "text-decoration": [/^(none|underline|line-through)$/i],
    "font-size": [/^\d+(\.\d+)?(px|em|rem|%)$/i],
    "line-height": [/^\d+(\.\d+)?(px|em|rem|%)?$/i],
    "margin-left": [/^\d+(\.\d+)?(px|em|rem|%)$/i],
    "margin-right": [/^\d+(\.\d+)?(px|em|rem|%)$/i],
    "text-indent": [/^-?\d+(\.\d+)?(px|em|rem|%)$/i],
    width: [/^\d+(\.\d+)?(px|em|rem|%)$/i, /^auto$/i],
    "max-width": [/^\d+(\.\d+)?(px|em|rem|%)$/i],
  },
};

/** 去掉 Markdown 顶部 frontmatter（对齐 web / Android / Flutter）。 */
function stripFrontmatter(text) {
  const match = /^---\r?\n[\s\S]*?\r?\n---\r?\n?/.exec(text);
  return match ? text.slice(match[0].length) : text;
}

/**
 * 把文档里的相对地址改写成文件服务上的绝对地址。
 * 只放行 http/https/mailto/tel，图片额外允许 data:image。
 */
function rewriteUrl(rawUrl, baseDirUrl, { image = false } = {}) {
  if (typeof rawUrl !== "string") return null;
  const url = rawUrl.trim();
  if (!url) return null;
  if (url.startsWith("#")) return url;

  const lower = url.toLowerCase();
  if (lower.startsWith("javascript:") || lower.startsWith("vbscript:")) return null;
  if (lower.startsWith("data:")) {
    return image && /^data:image\/(png|jpe?g|gif|webp|bmp);/i.test(url) ? url : null;
  }
  if (lower.startsWith("mailto:") || lower.startsWith("tel:")) return url;
  if (lower.startsWith("http://") || lower.startsWith("https://")) return url;
  if (lower.startsWith("//")) return `https:${url}`;
  try {
    return new URL(url, baseDirUrl).toString();
  } catch {
    return null;
  }
}

function sanitizeRenderedHtml(html, baseDirUrl) {
  const rewriteAttrs = (attribs, isImage) => {
    const next = { ...attribs };
    if (isImage) {
      const src = rewriteUrl(next.src, baseDirUrl, { image: true });
      if (src) next.src = src;
      else delete next.src;
      delete next.srcset;
      next.loading = "lazy";
    } else if (next.href) {
      const href = rewriteUrl(next.href, baseDirUrl);
      if (href) {
        next.href = href;
        if (/^https?:\/\//i.test(href)) {
          next.target = "_blank";
          next.rel = "noopener noreferrer nofollow";
        }
      } else {
        delete next.href;
      }
    }
    return next;
  };

  return sanitizeHtml(html || "", {
    allowedTags: ALLOWED_TAGS,
    allowedAttributes: ALLOWED_ATTRIBUTES,
    allowedSchemes: ["http", "https", "mailto", "tel"],
    allowedSchemesByTag: { img: ["http", "https", "data"] },
    allowedStyles: ALLOWED_STYLES,
    allowProtocolRelative: false,
    disallowedTagsMode: "discard",
    nonTextTags: ["script", "noscript", "textarea", "option", "style"],
    transformTags: {
      a: (tagName, attribs) => ({ tagName, attribs: rewriteAttrs(attribs, false) }),
      img: (tagName, attribs) => ({ tagName, attribs: rewriteAttrs(attribs, true) }),
    },
    exclusiveFilter: (frame) => frame.tag === "img" && !frame.attribs.src,
  });
}

async function convertToHtml(absPath, ext) {
  switch (ext) {
    case ".docx": {
      const buffer = await fs.readFile(absPath);
      const result = await mammoth.convertToHtml({ buffer });
      return result.value || "";
    }
    case ".md":
    case ".markdown": {
      const raw = await fs.readFile(absPath, "utf8");
      return await marked.parse(stripFrontmatter(raw));
    }
    case ".html":
    case ".htm": {
      return await fs.readFile(absPath, "utf8");
    }
    default:
      throw Object.assign(new Error(`不支持的文档类型: ${ext}`), { statusCode: 415 });
  }
}

// 进程内缓存：key = absPath，value = { version, result }。渲染结果只依赖文件内容，
// version 用 mtime+size，同名覆盖上传后自动失效。
const cache = new Map();
const CACHE_MAX_ENTRIES = 64;

function clearRenderCache() {
  cache.clear();
}

async function renderDocument({ relPath, absPath, publicBaseUrl }) {
  const ext = path.extname(absPath).toLowerCase();
  const stats = await fs.stat(absPath);
  const version = `${Math.trunc(stats.mtimeMs)}-${stats.size}`;

  if (ext === ".pdf") {
    return { type: "pdf", html: "", version };
  }
  if (!RENDERABLE_EXTENSIONS.has(ext)) {
    throw Object.assign(new Error(`不支持的文档类型: ${ext}`), { statusCode: 415 });
  }

  const cached = cache.get(absPath);
  if (cached && cached.version === version) {
    return cached.result;
  }

  const base = (publicBaseUrl || getPublicFileBaseUrl()).replace(/\/+$/, "");
  const dir = path.posix.dirname(String(relPath).replace(/\\/g, "/"));
  const encodedDir = encodeUrlPath(dir === "." ? "" : dir);
  const baseDirUrl = encodedDir ? `${base}/${encodedDir}/` : `${base}/`;

  let html;
  try {
    html = await convertToHtml(absPath, ext);
  } catch (err) {
    if (err && err.statusCode) throw err;
    throw Object.assign(new Error(`文档解析失败: ${err.message}`), { statusCode: 422 });
  }

  const clean = sanitizeRenderedHtml(html, baseDirUrl);
  const type = ext === ".md" || ext === ".markdown" ? "md" : ext.slice(1).replace(".", "");
  const result = { type: type === "htm" ? "html" : type, html: clean, version };

  if (cache.size >= CACHE_MAX_ENTRIES) {
    const firstKey = cache.keys().next().value;
    cache.delete(firstKey);
  }
  cache.set(absPath, { version, result });
  return result;
}

module.exports = {
  renderDocument,
  sanitizeRenderedHtml,
  rewriteUrl,
  stripFrontmatter,
  clearRenderCache,
  RENDERABLE_EXTENSIONS,
};
