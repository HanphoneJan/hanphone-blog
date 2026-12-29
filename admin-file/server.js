require('dotenv').config();
const express = require("express");
const multer = require("multer");
const path = require("path");
const fs = require("fs").promises;
const fsExists = require("fs").existsSync;
const cors = require("cors");
const rateLimit = require("express-rate-limit");
const swaggerUi = require('swagger-ui-express');
const swaggerJsdoc = require('swagger-jsdoc');
const { verifyToken } = require('./token');
const { logger, httpLogger } = require('./logger');
const {
  generateThumbnails,
  THUMB_WIDTHS,
  hasThumbnails,
  thumbnailNamePattern,
  thumbFileName,
  sourceVersion,
} = require('./lib/thumbnail');
const { encodeUrlPath, toPosixRelative, resolveInside } = require('./lib/paths');
const { getPublicFileBaseUrl, publicFileUrl } = require('./lib/public-url');
const { site: SITE_URL, www: WWW_URL, docs: DOCS_URL, legacyFile: LEGACY_FILE_URLS } = require('./lib/domains.generated');
const { renderDocument } = require('./lib/doc-render');
const {
  initVideo,
  enqueueVideoJob,
  getVideoMedia,
  getVideoPoster,
  deleteVideoAssets,
  deleteVideoNamespace,
  isVideoFile,
  resolveMediaPath,
} = require('./lib/video');
const app = express();

// 部署在 nginx 之后：让 req.ip 取 X-Forwarded-For 里的真实客户端 IP。
// 否则 express-rate-limit 会把所有请求都算成 nginx 的来源 IP，
// 匿名上传（/upload/avatar、/upload/public-image）的「每 IP」限流会变成全站共享额度。
app.set("trust proxy", 1);
const PORT = process.env.PORT || 4000;
const baseUploadDir = path.join(__dirname, "uploads");
const tempUploadDir = path.join(baseUploadDir, "temp"); // 定义临时目录
const avatarUploadDir = path.join(baseUploadDir, "blog", "avatars"); // 头像上传目录
const publicImageUploadDir = path.join(baseUploadDir, "blog", "public"); // 匿名公开图片目录（友链申请等）

// 【修复 1】temp 孤儿文件清理：启动时清一次 + 每 6 小时清一次，删除超过 24 小时未移动的文件
const TEMP_FILE_MAX_AGE_MS = 24 * 60 * 60 * 1000; // 24h
const TEMP_CLEANUP_INTERVAL_MS = 6 * 60 * 60 * 1000; // 6h

async function cleanupTempFiles() {
  let entries;
  try {
    entries = await fs.readdir(tempUploadDir);
  } catch (err) {
    if (err.code === "ENOENT") return; // 目录还不存在，跳过
    logger.error("读取 temp 目录失败:", { error: err.message });
    return;
  }
  const now = Date.now();
  let removed = 0;
  for (const entry of entries) {
    const filePath = path.join(tempUploadDir, entry);
    try {
      const stat = await fs.stat(filePath);
      if (!stat.isFile()) continue;
      if (now - stat.mtimeMs >= TEMP_FILE_MAX_AGE_MS) {
        await fs.unlink(filePath);
        removed++;
      }
    } catch (err) {
      logger.warn("清理 temp 文件失败:", { file: entry, error: err.message });
    }
  }
  if (removed > 0) {
    logger.info("temp 目录清理完成", { removed });
  }
}

/**
 * @swagger
 * components:
 *   securitySchemes:
 *     bearerAuth:
 *       type: http
 *       scheme: bearer
 *       bearerFormat: JWT
 */

// Swagger 配置
const swaggerOptions = {
  definition: {
    openapi: '3.0.0',
    info: {
      title: '文件管理服务器 API',
      version: '1.0.0',
      description: '文件上传、下载、管理接口文档',
    },
    servers: [
      {
        url: `http://localhost:${PORT}`,
        description: '本地服务器',
      },
      {
        url: getPublicFileBaseUrl(),
        description: '生产服务器',
      },
    ],
  },
  apis: ['./server.js', './token.js'], // 扫描的文件路径
};

const swaggerDocs = swaggerJsdoc(swaggerOptions);
app.use('/api-docs', swaggerUi.serve, swaggerUi.setup(swaggerDocs));

// 配置CORS（仅允许白名单域名）；站点域来自 config/domains.json，文件域由 PUBLIC_FILE_BASE_URL 推导
const allowedOrigins = new Set([
  SITE_URL,
  DOCS_URL,
  WWW_URL,
  ...LEGACY_FILE_URLS,
  new URL(getPublicFileBaseUrl()).origin,
  ...(process.env.CORS_ALLOWED_ORIGINS || "")
    .split(",")
    .map((origin) => origin.trim())
    .filter(Boolean),
]);
app.use(
  cors({
    origin: (origin, callback) => {
      if (!origin || allowedOrigins.has(origin)) {
        return callback(null, true);
      }
      const err = new Error("不允许的跨域来源");
      err.statusCode = 403;
      return callback(err);
    },
    methods: ["GET", "POST", "DELETE", "OPTIONS", "PUT", "HEAD"],
    allowedHeaders: ["Content-Type", "Authorization", "Token", "Range", "X-Internal-Key"],
    exposedHeaders: [
      "Content-Range",
      "Accept-Ranges",
      "Content-Length",
      "Content-Disposition",
      "ETag",
    ],
  })
);

// 【修改 1】丰富了文件类型分类
const fileCategories = {
  images: [
    "image/jpeg",
    "image/png",
    "image/gif",
    "image/bmp",
    "image/svg+xml",
    "image/webp",
    "image/avif",
    "image/apng",
  ],
  videos: [
    "video/mp4",
    "video/mpeg",
    "video/quicktime",
    "video/x-msvideo",
    "video/x-matroska",
    "video/webm",
    "video/ogg",
    "video/x-flv",
    "video/x-ms-wmv",
  ],
  audios: [
    "audio/mpeg",
    "audio/wav",
    "audio/ogg",
    "audio/flac",
    "audio/aac",
    "audio/x-wav",
  ],
  codes: [
    "text/javascript",
    "application/javascript",
    "application/x-javascript",
    "text/x-python",
    "application/x-python",
    "text/x-php",
    "application/x-php",
    "text/x-java-source",
    "application/x-java-source",
    "text/x-c",
    "text/x-c++",
    "application/x-c",
    "application/x-c++",
    "text/x-ruby",
    "application/x-ruby",
    "text/x-go",
    "application/x-go",
    "text/typescript",
    "application/typescript",
    "text/html",
    "text/css",
    "text/xml",
    "application/json",
    "application/x-yaml",
    "text/yaml",
    "application/sql",
    "text/x-sql",
    "text/x-shellscript",
  ],
  documents: [
    "text/plain",
    "text/markdown",
    "application/pdf",
    "application/msword",
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    "application/vnd.ms-powerpoint",
    "application/vnd.openxmlformats-officedocument.presentationml.presentation",
    "application/vnd.ms-excel",
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "application/rtf",
    "application/vnd.oasis.opendocument.text",
    "application/vnd.oasis.opendocument.spreadsheet",
    "application/vnd.oasis.opendocument.presentation",
  ],
  archives: [
    "application/zip",
    "application/x-rar-compressed",
    "application/x-7z-compressed",
    "application/x-tar",
    "application/gzip",
    "application/x-gzip",
  ],
  fonts: [
    "font/ttf",
    "font/otf",
    "font/woff",
    "font/woff2",
    "application/x-font-ttf",
    "application/x-font-otf",
  ],
};

// 【修改 2】扩展了扩展名分类型映射
const extensionToCategory = {
  // Images
  ".jpg": "images",
  ".jpeg": "images",
  ".png": "images",
  ".gif": "images",
  ".bmp": "images",
  ".svg": "images",
  ".webp": "images",
  ".avif": "images",
  ".apng": "images",
  // Videos
  ".mp4": "videos",
  ".m4v": "videos",
  ".mpeg": "videos",
  ".mpg": "videos",
  ".mov": "videos",
  ".avi": "videos",
  ".mkv": "videos",
  ".webm": "videos",
  ".m2ts": "videos",
  ".mts": "videos",
  ".flv": "videos",
  ".wmv": "videos",
  ".ogv": "videos",
  // Audios
  ".mp3": "audios",
  ".wav": "audios",
  ".ogg": "audios",
  ".flac": "audios",
  ".aac": "audios",
  // Codes
  ".js": "codes",
  ".mjs": "codes",
  ".py": "codes",
  ".php": "codes",
  ".java": "codes",
  ".c": "codes",
  ".cpp": "codes",
  ".cc": "codes",
  ".h": "codes",
  ".hpp": "codes",
  ".rb": "codes",
  ".go": "codes",
  ".ts": "codes",
  ".tsx": "codes",
  ".html": "codes",
  ".htm": "codes",
  ".css": "codes",
  ".scss": "codes",
  ".less": "codes",
  ".json": "codes",
  ".xml": "codes",
  ".yaml": "codes",
  ".yml": "codes",
  ".toml": "codes",
  ".ini": "codes",
  ".conf": "codes",
  ".sql": "codes",
  ".sh": "codes",
  ".bash": "codes",
  ".zsh": "codes",
  ".swift": "codes",
  ".kt": "codes",
  ".rs": "codes",
  ".dart": "codes",
  ".vue": "codes",
  ".svelte": "codes",
  // Documents
  ".txt": "documents",
  ".md": "documents",
  ".pdf": "documents",
  ".doc": "documents",
  ".docx": "documents",
  ".ppt": "documents",
  ".pptx": "documents",
  ".xls": "documents",
  ".xlsx": "documents",
  ".rtf": "documents",
  ".odt": "documents",
  ".ods": "documents",
  ".odp": "documents",
  // Archives
  ".zip": "archives",
  ".rar": "archives",
  ".7z": "archives",
  ".tar": "archives",
  ".gz": "archives",
  ".tgz": "archives",
  // Fonts
  ".ttf": "fonts",
  ".otf": "fonts",
  ".woff": "fonts",
  ".woff2": "fonts",
  ".eot": "fonts",
};

/**
 * 确保目录存在，如果不存在则创建
 * @param {string} dirPath - 目录路径
 */
async function ensureDirectoryExists(dirPath) {
  try {
    if (!fsExists(dirPath)) {
      logger.info(`目录不存在，正在创建: ${dirPath}`);
      await fs.mkdir(dirPath, { recursive: true });
      logger.info(`目录创建成功: ${dirPath}`);
    }
  } catch (err) {
    logger.error(`创建目录失败 ${dirPath}:`, { error: err.message, stack: err.stack });
    throw err;
  }
}

// 初始化基础、临时、头像和匿名公开图片上传目录
Promise.all([
  ensureDirectoryExists(baseUploadDir),
  ensureDirectoryExists(tempUploadDir),
  ensureDirectoryExists(avatarUploadDir),
  ensureDirectoryExists(publicImageUploadDir),
])
  .then(() => logger.info(`基础、临时、头像和匿名公开图片上传目录准备就绪`))
  .catch((err) => logger.error("初始化目录失败:", { error: err.message, stack: err.stack }));

// 头像上传速率限制器（每IP每小时最多5次上传）
const avatarUploadLimiter = rateLimit({
  windowMs: 60 * 60 * 1000, // 1小时
  max: 5, // 最多5次请求
  message: {
    error: "上传频率过高，请稍后再试",
    retryAfter: "3600"
  },
  standardHeaders: true,
  legacyHeaders: false
});

// 匿名公开图片上传速率限制器（每IP每小时最多10次：一次友链申请需要头像 + 站点截图）
const publicImageUploadLimiter = rateLimit({
  windowMs: 60 * 60 * 1000, // 1小时
  max: 10, // 最多10次请求
  message: {
    error: "上传频率过高，请稍后再试",
    retryAfter: "3600"
  },
  standardHeaders: true,
  legacyHeaders: false
});

// 确定文件分类
function getFileCategory(mimetype, filename) {
  for (const [category, types] of Object.entries(fileCategories)) {
    if (types.includes(mimetype)) {
      return category;
    }
  }

  const ext = path.extname(filename).toLowerCase();
  if (extensionToCategory[ext]) {
    return extensionToCategory[ext];
  }

  return "others";
}

async function fileExists(filePath) {
  try {
    await fs.access(filePath);
    return true;
  } catch {
    return false;
  }
}

/**
 * 获取完整的文件存储路径，遵循新的优先级规则
 * @param {string} category - 指定的分类
 * @param {string} namespace - 指定的命名空间
 * @param {string} mimetype - 文件的MIME类型
 * @param {string} filename - 文件名
 * @returns {string} 完整的存储目录路径
 */
function getFullStoragePath(category, namespace, mimetype, filename) {
  // 1. 优先按指定的分类存储
  if (category) {
    return path.join(baseUploadDir, category);
  }
  // 2. 若为空则按指定的namespace存储
  if (namespace) {
    return path.join(baseUploadDir, namespace);
  }
  // 3. 都空才按类型存储
  const autoCategory = getFileCategory(mimetype, filename);
  return path.join(baseUploadDir, autoCategory);
}

/**
 * 【修复 3】路径穿越校验：确保拼接后的目标路径不越出 uploads 根目录
 */
function assertInsideUploadDir(targetPath) {
  const resolvedBase = path.resolve(baseUploadDir);
  const resolvedTarget = path.resolve(targetPath);
  if (
    resolvedTarget === resolvedBase ||
    !resolvedTarget.startsWith(resolvedBase + path.sep)
  ) {
    const err = new Error("非法的路径");
    err.statusCode = 400;
    throw err;
  }

  // .video 是视频派生资源目录，只能通过 /hls 静态访问，不能出现在文件管理/上传路径里
  const rel = path.relative(resolvedBase, resolvedTarget);
  if (rel === ".video" || rel.startsWith(`.video${path.sep}`)) {
    const err = new Error("非法的路径");
    err.statusCode = 400;
    throw err;
  }
}

/**
 * 为已落盘的图片生成缩略图，并组装成可直接返回给前端的字段。
 * 缩略图失败不影响原图上传成功，因此这里吞掉所有异常，只记录日志。
 *
 * @param {string} absPath 源文件绝对路径
 * @param {string} relPath 源文件相对 baseUploadDir 的路径（未编码）
 * @returns {Promise<{width:number|null,height:number|null,thumbPath:string|null,thumbs:Object}>}
 */
async function buildImageMeta(absPath, relPath) {
  try {
    const { width, height, thumbs } = await generateThumbnails(absPath, relPath);

    // 优先返回 800w 作为列表页默认缩略图（4 列瀑布流在 1440px 屏上约 360px/列，留足 2x  retina 余量）
    const preferredWidth = 800;
    const thumbRel =
      thumbs[String(preferredWidth)] ||
      thumbs[String(preferredWidth / 2)] ||
      null;

    const encodedThumbs = {};
    for (const key of THUMB_WIDTHS.map(String)) {
      encodedThumbs[key] = thumbs[key] ? publicFileUrl(encodeUrlPath(thumbs[key])) : null;
    }

    return {
      width,
      height,
      thumbPath: thumbRel ? publicFileUrl(encodeUrlPath(thumbRel)) : null,
      thumbs: encodedThumbs,
    };
  } catch (err) {
    logger.warn("生成缩略图失败（已忽略，不影响原图）", {
      file: relPath,
      error: err.message,
    });
    return { width: null, height: null, thumbPath: null, thumbs: {} };
  }
}

/**
 * 修复ISO-8859-1编码的中文文件名
 */
function fixFileNameEncoding(originalName) {
  try {
    return Buffer.from(originalName, "latin1").toString("utf8");
  } catch (err) {
    logger.warn("文件名编码转换失败", { originalName, error: err.message });
    return originalName;
  }
}

// 配置multer存储
const storage = multer.diskStorage({
  // 目标目录：统一使用临时目录
  destination: async function (req, file, cb) {
    try {
      // 确保临时目录存在
      await ensureDirectoryExists(tempUploadDir);
      cb(null, tempUploadDir);
    } catch (err) {
      logger.error("设置临时存储目录失败:", { error: err.message, stack: err.stack });
      cb(err);
    }
  },
  // 文件名：保持原样，如果存在则加时间戳
  filename: async function (req, file, cb) {
    try {
      const originalName = fixFileNameEncoding(file.originalname);
      const ext = path.extname(originalName);
      const nameWithoutExt = path.basename(originalName, ext);

      // 检查原文件名是否存在
      let filePath = path.join(tempUploadDir, originalName);
      let exists = await fileExists(filePath);

      if (!exists) {
        return cb(null, originalName);
      }

      // 文件名存在时添加时间戳
      const timestamp = Date.now();
      const uniqueName = `${nameWithoutExt}-${timestamp}${ext}`;
      cb(null, uniqueName);
    } catch (err) {
      logger.error("生成文件名时出错:", { error: err.message, stack: err.stack });
      const uniqueName = `${Date.now()}-${Math.round(
        Math.random() * 1e9
      )}${path.extname(file.originalname)}`;
      cb(null, uniqueName);
    }
  },
});

// 【修改 3】配置multer，扩大文件大小限制到1GB
const upload = multer({
  storage,
  limits: {
    fileSize: 1 * 1024 * 1024 * 1024, // 1GB
  },
});

// 头像上传配置（仅限图片，大小限制5MB）
const avatarStorage = multer.diskStorage({
  destination: async function (req, file, cb) {
    try {
      await ensureDirectoryExists(avatarUploadDir);
      cb(null, avatarUploadDir);
    } catch (err) {
      logger.error("设置头像存储目录失败:", { error: err.message, stack: err.stack });
      cb(err);
    }
  },
  filename: async function (req, file, cb) {
    try {
      cb(null, fixFileNameEncoding(file.originalname));
    } catch (err) {
      logger.error("生成头像文件名时出错:", { error: err.message, stack: err.stack });
      cb(null, `avatar-${Date.now()}${path.extname(file.originalname)}`);
    }
  },
});

// 头像 / 公开图片上传过滤器（仅限位图）
//
// 不再接受 SVG（2026-12 安全评估 M-05）：SVG 是 XML，可以内嵌 <script>/onload，
// 而文件域对它按 image/svg+xml inline 返回，等于允许匿名往文件域同源投放
// 可执行脚本的“图片”。需要矢量图请在前端转成 PNG 再传。
const avatarFileFilter = (req, file, cb) => {
  const allowedMimetypes = [
    "image/jpeg",
    "image/png",
    "image/gif",
    "image/webp",
    "image/avif"
  ];
  
  const ext = path.extname(file.originalname).toLowerCase();
  const allowedExtensions = [".jpg", ".jpeg", ".png", ".gif", ".webp", ".avif"];
  
  if (allowedMimetypes.includes(file.mimetype) && allowedExtensions.includes(ext)) {
    cb(null, true);
  } else {
    const err = new Error("仅限上传图片文件（jpg, jpeg, png, gif, webp, avif）");
    err.statusCode = 400;
    cb(err, false);
  }
};

// 头像上传配置
const uploadAvatar = multer({
  storage: avatarStorage,
  limits: {
    fileSize: 5 * 1024 * 1024, // 5MB
  },
  fileFilter: avatarFileFilter,
});

// 匿名公开图片上传配置（仅限图片，大小限制10MB；只写入固定的 blog/public 目录）
const publicImageStorage = multer.diskStorage({
  destination: async function (req, file, cb) {
    try {
      await ensureDirectoryExists(publicImageUploadDir);
      cb(null, publicImageUploadDir);
    } catch (err) {
      logger.error("设置公开图片存储目录失败:", { error: err.message, stack: err.stack });
      cb(err);
    }
  },
  filename: async function (req, file, cb) {
    try {
      const originalName = fixFileNameEncoding(file.originalname);
      const ext = path.extname(originalName).toLowerCase();
      // 匿名字段：只保留 ASCII 安全字符，避免路径穿越和怪异文件名
      const safeBase = path.basename(originalName, path.extname(originalName))
        .replace(/[^a-zA-Z0-9_-]/g, "_") || "image";
      let name = `${safeBase}${ext}`;
      // 同名文件已存在时加时间戳，避免直接覆盖他人上传的图片
      if (await fileExists(path.join(publicImageUploadDir, name))) {
        name = `${safeBase}-${Date.now()}${ext}`;
      }
      cb(null, name);
    } catch (err) {
      logger.error("生成公开图片文件名时出错:", { error: err.message, stack: err.stack });
      cb(null, `public-image-${Date.now()}${path.extname(file.originalname)}`);
    }
  },
});

const uploadPublicImage = multer({
  storage: publicImageStorage,
  limits: {
    fileSize: 10 * 1024 * 1024, // 10MB
  },
  fileFilter: avatarFileFilter,
});


// 辅助函数：从 Authorization header 中提取 token
const extractToken = (authHeader) => {
  if (!authHeader) {
    return null;
  }

  // 去除首尾的空格
  let token = authHeader.trim();
  
  // 处理 Bearer 前缀（可能带引号）
  if (token.toLowerCase().startsWith('bearer')) {
    token = token.substring(6).trim(); // 移除 "bearer"（6个字符）
  }
  
  // 处理可能包裹在 token 外层的单引号或双引号
  if ((token.startsWith('"') && token.endsWith('"')) || 
      (token.startsWith("'") && token.endsWith("'"))) {
    token = token.slice(1, -1);
  }
  
  return token.trim();
};

// Token 验证中间件
const authenticateToken = (req, res, next) => {
  // 内部服务调用（服务间通信，如 blog server 回收文件），通过 x-internal-key 认证
  const internalKey = req.headers["x-internal-key"];
  if (
    internalKey &&
    process.env.INTERNAL_API_KEY &&
    internalKey === process.env.INTERNAL_API_KEY
  ) {
    req.internal = true;
    return next();
  }

  // 检查是否是公开接口（不需要认证）
  const publicPaths = ['/upload/avatar', '/upload/public-image'];
  if (publicPaths.includes(req.path)) {
    return next(); // 跳过认证
  }
  
  // 优先使用 'Authorization' header，其次使用 'Token' header
  // HTTP header 名称是大小写不敏感的，使用小写是更常见的 Node.js/Express 实践。
  const authHeader = req.headers['authorization'] || req.headers['token'];

  // 使用辅助函数提取 token
  const token = extractToken(authHeader);

  if (!token) {
    return res.status(401).json({ error: "缺少访问令牌" });
  }

  // 假设 verifyToken 是您验证 token 的函数
  const decoded = verifyToken(token);
  if (!decoded) {
    return res.status(403).json({ error: "无效的访问令牌" });
  }

  // 角色校验：只验签名不验角色时，任何普通登录用户都能枚举/上传/删除托管文件
  // （2026-12 安全评估 H-01）。内部服务调用走上面的 x-internal-key 分支，不受影响。
  const userType = decoded.userType;
  if (userType !== "1" && userType !== 1) {
    logger.warn("拒绝非管理员访问文件接口", {
      path: req.path,
      method: req.method,
      userId: decoded.userId,
      userType,
    });
    return res.status(403).json({ error: "需要管理员权限" });
  }

  req.user = decoded;
  next();
};

// HTTP 请求日志中间件
app.use((req, res, next) => {
  const start = Date.now();
  
  // 记录请求开始
  httpLogger.info({
    type: 'request',
    method: req.method,
    url: req.url,
    ip: req.ip,
    userAgent: req.get('User-Agent'),
    timestamp: new Date().toISOString()
  });

  // 重写 res.json 以记录响应
  const originalJson = res.json.bind(res);
  res.json = function(data) {
    const duration = Date.now() - start;
    
    httpLogger.info({
      type: 'response',
      method: req.method,
      url: req.url,
      statusCode: res.statusCode,
      duration: `${duration}ms`,
      timestamp: new Date().toISOString(),
      userId: req.user ? req.user.id : null,
      response: data.error ? { error: data.error } : { code: data.code }
    });
    
    return originalJson(data);
  };

  next();
});

// 解析请求体
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// ---------------------------------------------------------------------------
// 媒体派生资源：HLS 播放 / 视频海报 / 按需缩略图
//
// 原片永远保留在 uploads 原路径；这里只读 uploads/.video 下的派生文件。
// /media/meta、/media/poster.jpg、/media/thumb 是动态接口；
// HLS 分片/playlists 走 /hls/ 静态前缀。
// ---------------------------------------------------------------------------
const videoDerivedDir = path.join(baseUploadDir, ".video");

// 同一张图并发请求时只生成一次缩略图，避免 sharp 重复解码
const thumbInflight = new Map();
function ensureThumbnails(absPath, relPath) {
  if (!thumbInflight.has(absPath)) {
    const task = generateThumbnails(absPath, relPath).finally(() => {
      thumbInflight.delete(absPath);
    });
    thumbInflight.set(absPath, task);
  }
  return thumbInflight.get(absPath);
}

/**
 * @swagger
 * /media/meta:
 *   get:
 *     summary: 获取视频派生资源信息（公共）
 *     description: 返回原片地址、下载地址、HLS 地址、海报与转码状态；没有 HLS 时前端回退原片。
 *     tags: [Media]
 *     parameters:
 *       - in: query
 *         name: path
 *         required: true
 *         schema:
 *           type: string
 *         description: 相对 uploads 的路径，如 blog/essay/foo.mp4
 *     responses:
 *       200:
 *         description: 成功
 *       404:
 *         description: 文件不存在
 */
app.get("/media/meta", async (req, res) => {
  try {
    const { rel, abs } = resolveMediaPath(req.query.path);
    const media = await getVideoMedia(rel, abs);
    if (!media) {
      return res.status(400).json({ error: "不是视频文件" });
    }
    res.setHeader("Cache-Control", "no-store");
    res.json({ code: 200, ...media });
  } catch (err) {
    const status = err.statusCode || 500;
    if (status >= 500) {
      logger.error("获取视频信息失败:", { error: err.message, path: req.query.path });
      return res.status(500).json({ error: "获取视频信息失败" });
    }
    res.status(status).json({ error: err.message });
  }
});

/**
 * @swagger
 * /media/poster.jpg:
 *   get:
 *     summary: 获取视频封面（公共）
 *     tags: [Media]
 *     parameters:
 *       - in: query
 *         name: path
 *         required: true
 *         schema:
 *           type: string
 *     responses:
 *       200:
 *         description: 返回 JPEG 封面
 *       404:
 *         description: 尚未生成封面
 */
app.get(["/media/poster", "/media/poster.jpg"], async (req, res) => {
  try {
    const { rel, abs } = resolveMediaPath(req.query.path);
    const poster = await getVideoPoster(rel, abs);
    if (!poster) {
      return res.status(404).json({ error: "封面不存在或尚未生成" });
    }
    res.setHeader("Cache-Control", "public, max-age=86400");
    res.setHeader("X-Content-Type-Options", "nosniff");
    // 派生目录名是 .video，send 默认忽略 dotfiles，这里必须显式允许
    res.sendFile(poster, { dotfiles: "allow" }, (err) => {
      if (err && !res.headersSent) {
        res.status(err.status || 404).json({ error: "封面读取失败" });
      }
    });
  } catch (err) {
    const status = err.statusCode || 500;
    if (status >= 500) {
      logger.error("获取视频封面失败:", { error: err.message, path: req.query.path });
      return res.status(500).json({ error: "获取视频封面失败" });
    }
    res.status(status).json({ error: err.message });
  }
});

/**
 * @swagger
 * /media/thumb:
 *   get:
 *     summary: 按需获取图片缩略图（公共）
 *     description: 重定向到带内容版本号的 WebP；缺失时按需生成，生成失败/原图较小则回退原图。
 *     tags: [Media]
 *     parameters:
 *       - in: query
 *         name: path
 *         required: true
 *         schema:
 *           type: string
 *       - in: query
 *         name: w
 *         schema:
 *           type: integer
 *           enum: [320, 800, 1600]
 *     responses:
 *       302:
 *         description: 重定向到缩略图或原图
 */
app.get("/media/thumb", async (req, res) => {
  try {
    const { rel, abs } = resolveMediaPath(req.query.path);
    const requested = Number(req.query.w);
    const width = [320, 800, 1600].includes(requested) ? requested : 800;

    const stat = await fs.stat(abs).catch(() => null);
    if (!stat || !stat.isFile()) {
      return res.status(404).json({ error: "文件不存在" });
    }

    // GIF / SVG 等不适合作 WebP 缩略图的格式直接回原图
    if (!hasThumbnails(rel)) {
      res.setHeader("Cache-Control", "public, max-age=3600");
      return res.redirect(302, `/${encodeUrlPath(rel)}`);
    }

    const version = await sourceVersion(abs);
    const originalName = path.basename(rel);
    const fileName = thumbFileName(originalName, width, version);
    const dirRel = path.posix.dirname(rel);
    const thumbRel = dirRel === "." ? fileName : `${dirRel}/${fileName}`;
    const thumbAbs = path.join(path.dirname(abs), fileName);

    if (!fsExists(thumbAbs)) {
      await ensureThumbnails(abs, rel);
    }

    // 目标档位比原图还大时不会生成，回退原图
    const target = fsExists(thumbAbs) ? thumbRel : rel;
    res.setHeader("Cache-Control", "public, max-age=3600");
    res.redirect(302, `/${encodeUrlPath(target)}`);
  } catch (err) {
    const status = err.statusCode || 500;
    if (status >= 500) {
      logger.error("获取缩略图失败:", { error: err.message, path: req.query.path });
      return res.status(500).json({ error: "获取缩略图失败" });
    }
    res.status(status).json({ error: err.message });
  }
});

/**
 * @swagger
 * /media/transcode:
 *   post:
 *     summary: 手动触发视频转码（需要认证）
 *     description: 把视频加入后台 HLS 转码队列；原片不受影响。
 *     tags: [Media]
 *     security:
 *       - bearerAuth: []
 *     requestBody:
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             properties:
 *               path:
 *                 type: string
 *               force:
 *                 type: boolean
 *     responses:
 *       202:
 *         description: 已加入队列
 */
app.post("/media/transcode", authenticateToken, async (req, res) => {
  try {
    const body = req.body || {};
    const rawPath = body.path || req.query.path;
    const { rel, abs } = resolveMediaPath(rawPath);

    const stat = await fs.stat(abs).catch(() => null);
    if (!stat || !stat.isFile()) {
      return res.status(404).json({ error: "文件不存在" });
    }

    const force = Boolean(body.force || req.query.force);
    const job = enqueueVideoJob(abs, rel, { force });
    if (!job) {
      return res.status(400).json({ error: "不是视频文件" });
    }

    res.status(202).json({ code: 202, message: "已加入转码队列", ...job });
  } catch (err) {
    const status = err.statusCode || 500;
    if (status >= 500) {
      logger.error("触发视频转码失败:", { error: err.message, path: req.body?.path });
      return res.status(500).json({ error: "触发视频转码失败" });
    }
    res.status(status).json({ error: err.message });
  }
});

// HLS 分片 / playlists。目录名带源文件版本号，可安全长期缓存。
// 单独放在 /hls/ 前缀：这样 Cloudflare 只需给 /hls/* 加 Cache Rule，不会误伤 /media/meta。
app.use(
  "/hls",
  express.static(videoDerivedDir, {
    maxAge: "1y",
    immutable: true,
    etag: true,
    lastModified: true,
    index: false,
    setHeaders: (res, filePath) => {
      const ext = path.extname(filePath).toLowerCase();
      const derivedMime = {
        ".m3u8": "application/vnd.apple.mpegurl",
        ".ts": "video/mp2t",
        ".m4s": "video/iso.segment",
        ".mp4": "video/mp4",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
      };
      if (derivedMime[ext]) {
        res.setHeader("Content-Type", derivedMime[ext]);
      }
      res.setHeader("Cache-Control", "public, max-age=31536000, immutable");
      // HLS 是公开资源，固定 ACAO: *，避免 Cloudflare 缓存了某个 Origin 的 ACAO
      // 后把 www / 非 www 的 hls.js 请求挡掉（全局 CORS 是按 Origin 回显的）。
      res.setHeader("Access-Control-Allow-Origin", "*");
      res.setHeader("X-Content-Type-Options", "nosniff");
    },
  })
);

/**
 * @swagger
 * /upload/avatar:
 *   post:
 *     summary: 上传头像（公共接口）
 *     description: 无需认证，仅支持图片（jpg/png/gif/webp/avif/svg），大小≤5MB，每IP每小时限5次。支持自定义文件名
 *     tags: [Avatar]
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [avatar]
 *             properties:
 *               avatar:
 *                 type: string
 *                 format: binary
 *                 description: 头像图片（字段名必须是avatar）
 *               filename:
 *                 type: string
 *                 description: 自定义文件名（可选，不包含扩展名）
 *     responses:
 *       200:
 *         description: 上传成功
 *         content:
 *           application/json:
 *             example: { "code": 200, "message": "头像上传成功", "url": "https://file.hanphone.cn/blog/avatars/avatar-xxx.jpg" }
 *       400:
 *         description: 未上传文件或文件类型不支持
 *       413:
 *         description: 文件大小超过5MB限制
 *       429:
 *         description: 上传频率过高
 *       500:
 *         description: 服务器内部错误
 */
// 公共头像上传接口（无需认证，但有速率限制）
app.post("/upload/avatar", avatarUploadLimiter, uploadAvatar.single("avatar"), async (req, res) => {
  if (!req.file) {
    return res.status(400).json({ error: "没有文件被上传" });
  }

  try {
    const fixedName = fixFileNameEncoding(req.file.originalname);
    const ext = path.extname(fixedName);
    const customFilename = req.body.filename;
    
    let finalFilename;
    if (customFilename && typeof customFilename === 'string' && customFilename.trim()) {
      // 使用自定义文件名（清理非法字符）
      const safeFilename = customFilename.trim().replace(/[^a-zA-Z0-9_-]/g, '_');
      finalFilename = `${safeFilename}${ext}`;
    } else {
      // 使用原始文件名（清理非法字符）
      const originalNameWithoutExt = path.basename(fixedName, ext);
      const safeOriginalName = originalNameWithoutExt.replace(/[^a-zA-Z0-9_-]/g, '_');
      finalFilename = `${safeOriginalName}${ext}`;
    }
    
    // 检查并处理文件名冲突
    const finalPath = path.join(avatarUploadDir, finalFilename);
    if (await fileExists(finalPath)) {
      // 文件已存在，添加时间戳
      const nameWithoutExt = path.basename(finalFilename, ext);
      const timestamp = Date.now();
      finalFilename = `${nameWithoutExt}-${timestamp}${ext}`;
    }
    
    // 移动文件到最终位置并重命名（multer 已落盘到 avatarUploadDir，仅当文件名变化时重命名）
    const storedPath = req.file.path;
    const finalFilePath = path.join(avatarUploadDir, finalFilename);
    if (storedPath !== finalFilePath) {
      await fs.rename(storedPath, finalFilePath);
    }
    
    // 构建返回的URL
    const encodedFilename = encodeURIComponent(finalFilename);
    const urlPath = `blog/avatars/${encodedFilename}`;

    res.json({
      code: 200,
      message: "头像上传成功",
      url: publicFileUrl(urlPath),
      filename: finalFilename,
      originalName: fixedName,
      mimetype: req.file.mimetype,
      size: req.file.size,
    });
  } catch (err) {
    logger.error("处理头像上传时出错:", { error: err.message, stack: err.stack, filename: req.file?.filename });
    if (req.file && req.file.path) {
      await fs.unlink(req.file.path).catch((e) => logger.error("删除头像文件失败:", { error: e.message }));
    }
    res.status(500).json({ error: "头像上传失败" });
  }
});

// 公共图片上传接口：给未登录场景用（如「申请友链」的头像与站点截图）。
// 无鉴权 + 每IP每小时限流 10 次 + 仅图片 ≤10MB；固定写入 blog/public，
// 不接受客户端传 namespace/category，避免匿名用户往任意目录写文件。
// 字段名 file；返回结构与 /upload/avatar 保持一致。
app.post(
  "/upload/public-image",
  publicImageUploadLimiter,
  uploadPublicImage.single("file"),
  async (req, res) => {
    if (!req.file) {
      return res.status(400).json({ error: "没有文件被上传" });
    }

    try {
      // 文件名与冲突处理都在 multer storage 里完成（落盘即最终名），这里不再重命名，
      // 否则会把刚写好的同名文件误判成冲突、给每个文件都加时间戳。
      const fixedName = fixFileNameEncoding(req.file.originalname);
      const finalFilename = req.file.filename;
      const encodedFilename = encodeURIComponent(finalFilename);

      res.json({
        code: 200,
        message: "上传成功",
        url: publicFileUrl(`blog/public/${encodedFilename}`),
        filename: finalFilename,
        originalName: fixedName,
        mimetype: req.file.mimetype,
        size: req.file.size,
      });
    } catch (err) {
      logger.error("处理公开图片上传时出错:", {
        error: err.message,
        stack: err.stack,
        filename: req.file?.filename,
      });
      // 清理可能残留的半截文件
      if (req.file && req.file.path) {
        await fs
          .unlink(req.file.path)
          .catch((e) => logger.error("删除公开图片文件失败:", { error: e.message }));
      }
      res.status(500).json({ error: "图片上传失败" });
    }
  }
);

/**
 * @swagger
 * /upload:
 *   post:
 *     summary: 上传文件（需要认证）
 *     description: 需要认证的文件上传接口，支持多种文件类型和分类，最大1GB
 *     tags: [File]
 *     security:
 *       - bearerAuth: []
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [file]
 *             properties:
 *               file:
 *                 type: string
 *                 format: binary
 *                 description: 要上传的文件
 *               category:
 *                 type: string
 *                 enum: [images, videos, audios, codes, documents, archives, fonts]
 *                 description: 文件分类（可选，自动识别）
 *               namespace:
 *                 type: string
 *                 description: 命名空间（可选，用于组织文件）
 *     responses:
 *       200:
 *         description: 文件上传成功
 *         content:
 *           application/json:
 *             example: { "code": 200, "message": "文件上传成功", "url": "https://file.hanphone.cn/images/example.jpg", "filename": "xxx.jpg" }
 *       400:
 *         description: 没有文件被上传
 *       401:
 *         description: 缺少或无效的访问令牌
 *       413:
 *         description: 文件大小超过1GB限制
 *       500:
 *         description: 文件处理失败
 */
// 上传文件接口
app.post("/upload", authenticateToken, upload.single("file"), async (req, res) => {
  if (!req.file) {
    return res.status(400).json({ error: "没有文件被上传" });
  }

  try {
    const category = req.body.category || req.query.category;
    const namespace = req.body.namespace || req.query.namespace;
    const fixedName = fixFileNameEncoding(req.file.originalname);

    // 1. 决定最终的存储目录
    const finalDir = getFullStoragePath(
      category,
      namespace,
      req.file.mimetype,
      fixedName
    );
    await ensureDirectoryExists(finalDir);

    // 2. 构建最终的文件路径
    const finalPath = path.join(finalDir, req.file.filename);
    assertInsideUploadDir(finalPath);

    // 3. 如果最终路径和初始路径不同，则移动文件
    if (req.file.path !== finalPath) {
      logger.info(`文件从临时目录移动到最终目录`, {
        from: req.file.path,
        to: finalPath,
        filename: req.file.filename
      });
      await fs.rename(req.file.path, finalPath);
      // 更新 req.file 对象，使其反映新位置，方便后续使用
      req.file.path = finalPath;
    }

    // 4. 构建返回的URL
    let urlDir;
    let finalCategoryForResponse = null;

    if (category) {
      urlDir = category;
      finalCategoryForResponse = category;
    } else if (namespace) {
      urlDir = namespace;
      finalCategoryForResponse = null; // 按namespace存储时，分类为null
    } else {
      finalCategoryForResponse = getFileCategory(req.file.mimetype, fixedName);
      urlDir = finalCategoryForResponse;
    }

    // 按路径段逐段编码，保留 / 分隔符（避免整串编码产生 %2F）
    const urlPath = encodeUrlPath(`${urlDir}/${req.file.filename}`);

    // 5. 生成缩略图（仅图片；失败不影响原图上传）
    const relPath = `${urlDir}/${req.file.filename}`;
    const imageMeta = await buildImageMeta(finalPath, relPath);

    // 6. 视频：原片保留，异步生成 HLS 派生资源（不阻塞上传响应）
    const videoJob = isVideoFile(relPath) ? enqueueVideoJob(finalPath, relPath) : null;

    // 7. 返回成功响应
    res.json({
      code: 200,
      message: "文件上传成功",
      url: publicFileUrl(urlPath),
      filename: req.file.filename,
      category: finalCategoryForResponse,
      namespace: namespace || null,
      originalName: fixedName,
      mimetype: req.file.mimetype,
      size: req.file.size,
      width: imageMeta.width,
      height: imageMeta.height,
      thumbPath: imageMeta.thumbPath,
      thumbs: imageMeta.thumbs,
      media: videoJob,
    });
  } catch (err) {
    logger.error("处理上传文件时出错:", { error: err.message, stack: err.stack, filename: req.file?.filename });
    // 如果移动失败，可以尝试删除临时文件
    if (req.file && req.file.path) {
      await fs
        .unlink(req.file.path)
        .catch((e) => logger.error("删除临时文件失败:", { error: e.message }));
    }
    res.status(500).json({ error: "文件处理失败" });
  }
});

/**
 * @swagger
 * /upload/batch:
 *   post:
 *     summary: 批量上传文件（需要认证）
 *     description: 一次上传多个文件，最多20个，每个最大1GB
 *     tags: [File]
 *     security:
 *       - bearerAuth: []
 *     requestBody:
 *       required: true
 *       content:
 *         multipart/form-data:
 *           schema:
 *             type: object
 *             required: [files]
 *             properties:
 *               files:
 *                 type: array
 *                 items:
 *                   type: string
 *                   format: binary
 *                 description: 要上传的多个文件（字段名必须是 files）
 *               category:
 *                 type: string
 *                 enum: [images, videos, audios, codes, documents, archives, fonts]
 *                 description: 文件分类（可选，自动识别）
 *               namespace:
 *                 type: string
 *                 description: 命名空间（可选，用于组织文件）
 *     responses:
 *       200:
 *         description: 批量上传完成
 *         content:
 *           application/json:
 *             example: { "code": 200, "message": "批量上传完成", "total": 3, "success": 2, "failed": 1, "results": [{ "success": true, "filename": "xxx.jpg", "url": "https://file.hanphone.cn/..." }, { "success": false, "filename": "yyy.zip", "error": "文件处理失败" }] }
 *       400:
 *         description: 没有文件被上传
 *       401:
 *         description: 缺少或无效的访问令牌
 *       413:
 *         description: 单个文件大小超过1GB限制
 *       500:
 *         description: 批量处理时发生错误
 */
// 批量上传文件接口
app.post("/upload/batch", authenticateToken, upload.array("files", 20), async (req, res) => {
  if (!req.files || req.files.length === 0) {
    return res.status(400).json({ error: "没有文件被上传" });
  }

  const category = req.body.category || req.query.category;
  const namespace = req.body.namespace || req.query.namespace;

  const results = [];
  let successCount = 0;
  let failedCount = 0;

  for (const file of req.files) {
    try {
      const fixedName = fixFileNameEncoding(file.originalname);

      // 1. 决定最终的存储目录
      const finalDir = getFullStoragePath(
        category,
        namespace,
        file.mimetype,
        fixedName
      );
      await ensureDirectoryExists(finalDir);

      // 2. 构建最终的文件路径
      const finalPath = path.join(finalDir, file.filename);
      assertInsideUploadDir(finalPath);

      // 3. 如果最终路径和初始路径不同，则移动文件
      if (file.path !== finalPath) {
        logger.info(`批量上传：文件从临时目录移动到最终目录`, {
          from: file.path,
          to: finalPath,
          filename: file.filename
        });
        await fs.rename(file.path, finalPath);
        file.path = finalPath;
      }

      // 4. 构建返回的URL
      let urlDir;
      let finalCategoryForResponse = null;

      if (category) {
        urlDir = category;
        finalCategoryForResponse = category;
      } else if (namespace) {
        urlDir = namespace;
        finalCategoryForResponse = null;
      } else {
        finalCategoryForResponse = getFileCategory(file.mimetype, fixedName);
        urlDir = finalCategoryForResponse;
      }

      const urlPath = encodeUrlPath(`${urlDir}/${file.filename}`);

      // 生成缩略图（仅图片；失败不影响原图上传）
      const relPath = `${urlDir}/${file.filename}`;
      const imageMeta = await buildImageMeta(finalPath, relPath);

      // 视频原片保留，异步生成 HLS
      const videoJob = isVideoFile(relPath) ? enqueueVideoJob(finalPath, relPath) : null;

      results.push({
        success: true,
        filename: file.filename,
        originalName: fixedName,
        url: publicFileUrl(urlPath),
        category: finalCategoryForResponse,
        namespace: namespace || null,
        mimetype: file.mimetype,
        size: file.size,
        width: imageMeta.width,
        height: imageMeta.height,
        thumbPath: imageMeta.thumbPath,
        thumbs: imageMeta.thumbs,
        media: videoJob,
      });
      successCount++;
    } catch (err) {
      logger.error("批量上传处理单个文件失败:", { error: err.message, filename: file.originalname });
      // 尝试清理临时文件
      if (file.path) {
        await fs.unlink(file.path).catch((e) => logger.error("删除临时文件失败:", { error: e.message }));
      }
      results.push({
        success: false,
        filename: file.filename,
        originalName: fixFileNameEncoding(file.originalname),
        error: err.message || "文件处理失败",
      });
      failedCount++;
    }
  }

  res.json({
    code: 200,
    message: `批量上传完成，成功 ${successCount} 个，失败 ${failedCount} 个`,
    total: req.files.length,
    success: successCount,
    failed: failedCount,
    results,
  });
});

/**
 * @swagger
 * /delete:
 *   delete:
 *     summary: 删除文件或目录（需要认证）
 *     description: 删除指定路径下的文件或空目录
 *     tags: [File]
 *     security:
 *       - bearerAuth: []
 *     requestBody:
 *       required: true
 *       content:
 *         application/json:
 *           schema:
 *             type: object
 *             required: [name]
 *             properties:
 *               name:
 *                 type: string
 *                 description: 要删除的文件名或目录名
 *               namespace:
 *                 type: string
 *                 description: 命名空间（可选）
 *               category:
 *                 type: string
 *                 description: 文件分类（可选）
 *               parentNamespace:
 *                 type: string
 *                 description: 父命名空间（可选）
 *     responses:
 *       200:
 *         description: 删除成功
 *         content:
 *           application/json:
 *             example: { "code": 200, "message": "文件删除成功", "type": "file", "name": "xxx.jpg", "thumbnailCount": 3 }
 *       400:
 *         description: 请求错误（如目录不为空）
 *       401:
 *         description: 缺少或无效的访问令牌
 *       404:
 *         description: 目标不存在
 *       500:
 *         description: 删除时发生错误
 */
/**
 * 删除原图时顺带回收同目录下的缩略图。
 * 缩略图与原图同目录，命名为 `<原名stem>-<档位>w.<版本hash>.webp`，
 * 只删匹配模式的文件，best-effort：单个失败不影响原图删除结果。
 *
 * @param {string} absPath 已删除的原图绝对路径
 * @returns {Promise<number>} 删除的缩略图数量
 */
async function deleteSiblingThumbnails(absPath) {
  const base = path.basename(absPath);
  if (!hasThumbnails(base)) return 0;

  const dir = path.dirname(absPath);
  const pattern = thumbnailNamePattern(base);

  let entries;
  try {
    entries = await fs.readdir(dir);
  } catch (err) {
    logger.warn(`读取目录失败，跳过缩略图清理: ${dir}`, err.message);
    return 0;
  }

  let count = 0;
  for (const entry of entries) {
    if (!pattern.test(entry)) continue;
    try {
      await fs.unlink(path.join(dir, entry));
      count++;
    } catch (err) {
      logger.warn(`删除缩略图失败: ${entry}`, err.message);
    }
  }
  if (count > 0) {
    logger.info(`随原图删除缩略图 ${count} 个: ${base}`);
  }
  return count;
}

// 删除文件接口
app.delete("/delete", authenticateToken, async (req, res) => {
  try {
    const { name, namespace, category, parentNamespace, recursive } = req.body;

    if (!name) {
      return res.status(400).json({ error: "请提供要删除的名称" });
    }

    let targetPath;
    if (namespace) {
      targetPath = path.join(baseUploadDir, namespace, name);
    } else if (category) {
      targetPath = path.join(baseUploadDir, category, name);
    } else if (parentNamespace) {
      targetPath = path.join(baseUploadDir, parentNamespace, name);
    } else {
      targetPath = path.join(baseUploadDir, name);
    }

    // 【修复 3】路径安全校验：禁止越出上传根目录（防御 ../ 路径穿越）
    assertInsideUploadDir(targetPath);

    if (!(await fileExists(targetPath))) {
      return res
        .status(404)
        .json({
          error: "目标不存在",
          name,
          namespace,
          category,
          parentNamespace,
        });
    }

    const stats = await fs.stat(targetPath);

    if (stats.isFile()) {
      await fs.unlink(targetPath);
      // 缩略图与原图同目录、名字带原图 stem，删原图时一并回收，避免留下孤儿 webp
      const thumbnailCount = await deleteSiblingThumbnails(targetPath);
      // 视频原片删除后，所有版本的 HLS 派生目录也一并回收
      const videoAssets = await deleteVideoAssets(targetPath);
      res.json({
        code: 200,
        message: "文件删除成功",
        type: "file",
        name,
        namespace: namespace || parentNamespace || null,
        category: category || null,
        thumbnailCount,
        videoAssets,
      });
    } else if (stats.isDirectory()) {
      const items = await fs.readdir(targetPath);
      const relDir = toPosixRelative(baseUploadDir, targetPath);
      if (recursive) {
        await fs.rm(targetPath, { recursive: true, force: false });
        const videoNamespaceRemoved = await deleteVideoNamespace(relDir);
        return res.json({
          code: 200,
          message: "目录删除成功（含全部内容）",
          type: "directory",
          name,
          namespace: namespace || parentNamespace || null,
          category: category || null,
          itemCount: items.length,
          videoNamespaceRemoved: Boolean(videoNamespaceRemoved),
        });
      }
      if (items.length > 0) {
        return res
          .status(400)
          .json({
            error: "目录不为空，无法删除",
            type: "directory",
            name,
            namespace: namespace || parentNamespace || null,
            category: category || null,
            itemCount: items.length,
          });
      }
      await fs.rmdir(targetPath);
      const videoNamespaceRemoved = await deleteVideoNamespace(relDir);
      res.json({
        code: 200,
        message: "目录删除成功",
        type: "directory",
        name,
        namespace: namespace || parentNamespace || null,
        category: category || null,
        videoNamespaceRemoved: Boolean(videoNamespaceRemoved),
      });
    }
  } catch (err) {
    logger.error("删除操作失败:", { error: err.message, stack: err.stack, name: req.body.name });
    res.status(err.statusCode || 500).json({ error: err.statusCode ? err.message : "删除时发生错误" });
  }
});

/**
 * @swagger
 * /files:
 *   get:
 *     summary: 获取文件列表（需要认证）
 *     description: 获取指定命名空间或分类下的文件和目录列表
 *     tags: [File]
 *     security:
 *       - bearerAuth: []
 *     parameters:
 *       - in: query
 *         name: namespace
 *         schema:
 *           type: string
 *         description: 命名空间（与category二选一）
 *       - in: query
 *         name: category
 *         schema:
 *           type: string
 *           enum: [images, videos, audios, codes, documents, archives, fonts, others]
 *         description: 文件分类（与namespace二选一）
 *     responses:
 *       200:
 *         description: 获取文件列表成功
 *         content:
 *           application/json:
 *             example: { "code": 200, "message": "获取文件列表成功", "items": [{ "name": "xxx.jpg", "isDirectory": false, "size": 1024 }] }
 *       401:
 *         description: 缺少或无效的访问令牌
 *       404:
 *         description: 目录不存在
 *       500:
 *         description: 获取文件列表时发生错误
 */
// 获取文件列表接口
app.get("/files", authenticateToken, async (req, res) => {
  try {
    const { namespace, category } = req.query;

    if (!namespace && !category) {
      const items = await fs.readdir(baseUploadDir, { withFileTypes: true });
      const result = await Promise.all(items
        .filter((item) => item.name !== "temp" && item.name !== ".video")
        .map(async (item) => {
          const itemPath = path.join(baseUploadDir, item.name);
          const stats = await fs.stat(itemPath);
          return {
            name: item.name,
            isDirectory: item.isDirectory(),
            type: item.isDirectory() ? "namespace" : "file",
            size: stats.size,
            mtime: stats.mtime,
            birthtime: stats.birthtime,
          };
        }));
      return res.json({
        code: 200,
        message: "获取根目录内容成功",
        items: result,
      });
    }

    const targetDir = getFullStoragePath(category, namespace, "", "");
    assertInsideUploadDir(targetDir); // 【修复 3】防 namespace/category 穿越
    if (!(await fileExists(targetDir))) {
      return res.status(404).json({ error: "目录不存在", namespace, category });
    }

    const items = await fs.readdir(targetDir, { withFileTypes: true });
    const dirStats = await fs.stat(targetDir);

    const fileItems = await Promise.all(items.map(async (item) => {
      const itemPath = path.join(targetDir, item.name);
      const stats = await fs.stat(itemPath);
      return {
        name: item.name,
        isDirectory: item.isDirectory(),
        size: stats.size,
        mtime: stats.mtime,
        birthtime: stats.birthtime,
        category: !namespace ? category : null,
        namespace: namespace || null,
      };
    }));

    res.json({
      code: 200,
      message: "获取文件列表成功",
      items: fileItems,
      directoryInfo: {
        name: namespace || category,
        size: dirStats.size,
        mtime: dirStats.mtime,
        birthtime: dirStats.birthtime,
      },
      namespace,
      category,
    });
  } catch (err) {
    logger.error("获取文件列表失败:", { error: err.message, stack: err.stack, namespace: req.query.namespace, category: req.query.category });
    res.status(err.statusCode || 500).json({ error: err.statusCode ? err.message : "获取文件列表时发生错误" });
  }
});

/**
 * @swagger
 * /file:
 *   get:
 *     summary: 获取文件详情（需要认证）
 *     description: 获取指定文件的详细信息
 *     tags: [File]
 *     security:
 *       - bearerAuth: []
 *     parameters:
 *       - in: query
 *         name: filename
 *         required: true
 *         schema:
 *           type: string
 *         description: 文件名
 *       - in: query
 *         name: namespace
 *         schema:
 *           type: string
 *         description: 命名空间（与category二选一）
 *       - in: query
 *         name: category
 *         schema:
 *           type: string
 *           enum: [images, videos, audios, codes, documents, archives, fonts, others]
 *         description: 文件分类（与namespace二选一）
 *     responses:
 *       200:
 *         description: 获取文件详情成功
 *         content:
 *           application/json:
 *             example: { "code": 200, "message": "获取文件详情成功", "file": { "name": "xxx.jpg", "size": 1024, "url": "https://file.hanphone.cn/images/xxx.jpg" } }
 *       400:
 *         description: 参数错误（缺少文件名或命名空间/分类）
 *       401:
 *         description: 缺少或无效的访问令牌
 *       404:
 *         description: 文件不存在
 *       500:
 *         description: 获取文件详情时发生错误
 */
// 获取文件详情接口
app.get("/file", authenticateToken, async (req, res) => {
  try {
    const { filename, namespace, category } = req.query;
    if (!filename || (!namespace && !category)) {
      return res.status(400).json({ error: "请提供文件名和命名空间或分类" });
    }

    const targetDir = getFullStoragePath(category, namespace, "", "");
    assertInsideUploadDir(targetDir); // 【修复 3】防 namespace/category 穿越
    const filePath = path.join(targetDir, filename);

    if (!(await fileExists(filePath))) {
      return res
        .status(404)
        .json({ error: "文件不存在", filename, namespace, category });
    }

    const stats = await fs.stat(filePath);
    const ext = path.extname(filename).toLowerCase();
    let fileCategory = getFileCategory("", filename);

    let urlPath = "";
    if (namespace) {
      const encodedNamespace = encodeURIComponent(namespace);
      const encodedFilename = encodeURIComponent(filename);
      urlPath = `${encodedNamespace}/${encodedFilename}`;
    } else {
      const encodedCategory = encodeURIComponent(category);
      const encodedFilename = encodeURIComponent(filename);
      urlPath = `${encodedCategory}/${encodedFilename}`;
    }

    res.json({
      code: 200,
      message: "获取文件详情成功",
      file: {
        name: filename,
        originalName: filename,
        size: stats.size,
        mtime: stats.mtime,
        birthtime: stats.birthtime,
        extension: ext,
        category: fileCategory,
        namespace: namespace || null,
        url: publicFileUrl(urlPath),
        mimetype: extensionToCategory[ext]
          ? `${extensionToCategory[ext]}/${ext.substring(1)}`
          : "application/octet-stream",
      },
    });
  } catch (err) {
    logger.error("获取文件详情失败:", { error: err.message, stack: err.stack, filename: req.query.filename });
    res.status(err.statusCode || 500).json({ error: err.statusCode ? err.message : "获取文件详情时发生错误" });
  }
});

// 创建目录接口
app.post("/directory", authenticateToken, async (req, res) => {
  try {
    const { name, parentNamespace } = req.body;
    if (!name) {
      return res.status(400).json({ error: "请提供目录名称" });
    }
    let parentDir = baseUploadDir;
    if (parentNamespace) {
      parentDir = path.join(baseUploadDir, parentNamespace);
      if (!(await fileExists(parentDir))) {
        return res
          .status(404)
          .json({ error: "父命名空间不存在", parentNamespace });
      }
    }
    const newDirPath = path.join(parentDir, name);
    assertInsideUploadDir(newDirPath); // 【修复 3】防 name 含 ../ 穿越
    if (await fileExists(newDirPath)) {
      return res
        .status(409)
        .json({ error: "目录已存在", directoryName: name, parentNamespace });
    }
    await fs.mkdir(newDirPath, { recursive: true });
    res.json({
      code: 200,
      message: "目录创建成功",
      directoryName: name,
      parentNamespace,
      path: newDirPath,
    });
  } catch (err) {
    logger.error("创建目录失败:", { error: err.message, stack: err.stack, directoryName: req.body.name });
    res.status(err.statusCode || 500).json({ error: err.statusCode ? err.message : "创建目录时发生错误" });
  }
});

// 【新增】定义可以在浏览器中直接预览的文件扩展名集合
// 使用 Set 可以提高查找效率
// 可承载脚本的扩展名：只允许下载，不允许在文件域里 inline 执行
const scriptableExtensions = new Set([".svg", ".html", ".htm", ".xhtml", ".xml"]);

const previewableExtensions = new Set([
  // 图片
  ".jpg",
  ".jpeg",
  ".png",
  ".gif",
  ".bmp",
  ".svg",
  ".webp",
  ".avif",
  ".apng",
  // PDF
  ".pdf",
  // 音频
  ".mp3",
  ".wav",
  ".ogg",
  ".flac",
  ".aac",
  // 视频
  ".mp4",
  ".m4v",
  ".webm",
  ".ogg",
  ".mov",
  ".avi",
  ".mkv",
  ".m2ts",
  ".mts",
  ".flv",
  ".wmv",
  ".ogv",
]);

/**
 * 内部文库渲染接口（只允许 x-internal-key 调用，供博客后端 /docs/{docId}/render 转发）。
 *
 * GET /internal/docs/render?path=blog/docs/xxx.docx
 * 返回 { ok, type, html, version }；只允许读取 blog/docs/ 下的可渲染文档。
 */
app.get("/internal/docs/render", async (req, res) => {
  const internalKey = req.headers["x-internal-key"];
  if (
    !internalKey ||
    !process.env.INTERNAL_API_KEY ||
    internalKey !== process.env.INTERNAL_API_KEY
  ) {
    return res.status(401).json({ error: "缺少或无效的内部密钥" });
  }

  try {
    const relPath = String(req.query.path || "").replace(/\\/g, "/").replace(/^\/+/, "");
    if (!relPath.startsWith("blog/docs/") || relPath.includes("..")) {
      return res.status(400).json({ error: "只允许渲染 blog/docs/ 下的文档" });
    }
    const absPath = resolveInside(baseUploadDir, relPath);
    const stats = await fs.stat(absPath).catch(() => null);
    if (!stats || !stats.isFile()) {
      return res.status(404).json({ error: "文件不存在" });
    }
    const result = await renderDocument({ relPath, absPath });
    return res.json({ ok: true, ...result });
  } catch (err) {
    logger.error("文库渲染失败:", { error: err.message, path: req.query.path });
    return res.status(err.statusCode || 500).json({ error: err.statusCode ? err.message : "文库渲染失败" });
  }
});

// 提供文件静态访问
app.use(
  "/",
  express.static(baseUploadDir, {
    maxAge: "7d", // 延长缓存时间至7天
    etag: true, // 启用etag支持
    lastModified: true, // 启用last-modified支持
    index: false, // 禁用目录索引
    setHeaders: (res, filePath) => {
      const ext = path.extname(filePath).toLowerCase();
      const fileName = path.basename(filePath);

      // 【修改】扩展了 mimeTypes 映射，特别是增加了音频类型，以确保浏览器能正确识别
      const mimeTypes = {
        ".json": "application/json",
        ".pdf": "application/pdf",
        ".zip": "application/zip",
        ".txt": "text/plain",
        ".md": "text/markdown",
        ".html": "text/html",
        ".css": "text/css",
        ".js": "application/javascript",
        // .ts 在文件管理里是 TypeScript 代码；HLS 的 .ts 分片走 /hls 的独立 MIME 映射
        ".ts": "text/plain",
        ".png": "image/png",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".gif": "image/gif",
        ".svg": "image/svg+xml",
        ".webp": "image/webp", // 补充 webp
        ".bmp": "image/bmp", // 补充 bmp
        ".avif": "image/avif", // 补充 avif
        ".mp4": "video/mp4",
        ".m4v": "video/mp4",
        ".avi": "video/x-msvideo",
        ".webm": "video/webm",
        ".mov": "video/quicktime",
        ".mkv": "video/x-matroska",
        ".m2ts": "video/mp2t",
        ".mts": "video/mp2t",
        ".wmv": "video/x-ms-wmv",
        ".flv": "video/x-flv",
        ".ogv": "video/ogg",
        // 【新增】音频 MIME 类型，对预览至关重要
        ".mp3": "audio/mpeg",
        ".wav": "audio/wav",
        ".ogg": "audio/ogg",
        ".flac": "audio/flac",
        ".aac": "audio/aac",
      };

      if (mimeTypes[ext]) {
        res.setHeader("Content-Type", mimeTypes[ext]);
      }

      // 优化缓存头设置
      // 缩略图文件名带源文件版本号，内容不变 URL 就不变，可以永久缓存；
      // 原图/视频原件仍按 7 天 + stale-while-revalidate，避免同名覆盖后长期拿到旧文件。
      const isHashedThumb = /-(?:320|800|1600)w\.[0-9a-f]{8}\.webp$/i.test(fileName);
      if (isHashedThumb) {
        res.setHeader("Cache-Control", "public, max-age=31536000, immutable");
      } else {
        res.setHeader(
          "Cache-Control",
          "public, max-age=604800, stale-while-revalidate=86400"
        );
      }
      res.setHeader("X-Content-Type-Options", "nosniff");

      const encodedFileName = encodeURIComponent(fileName);

      // 【核心修改】根据URL参数和文件扩展名决定是预览还是下载
      const url = new URL(res.req.url, `http://${res.req.headers.host}`);
      const isDownload =
        url.searchParams.has("download") &&
        url.searchParams.get("download") === "1";

      if (isDownload) {
        // 如果URL中包含download=1参数，强制下载
        res.setHeader(
          "Content-Disposition",
          `attachment; filename="${encodedFileName}"; filename*=UTF-8''${encodedFileName}`
        );
      } else if (scriptableExtensions.has(ext)) {
        // 可承载脚本的"文档类"文件（SVG/HTML/XML）一律强制下载，并禁止其执行任何内容：
        // 即使历史文件里已经有带 <script> 的 SVG，也不会在文件域里跑起来（M-05）。
        res.setHeader(
          "Content-Disposition",
          `attachment; filename="${encodedFileName}"; filename*=UTF-8''${encodedFileName}`
        );
        res.setHeader("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; sandbox");
      } else if (previewableExtensions.has(ext)) {
        // 对于可预览的文件，设置为 inline，浏览器会尝试在窗口内打开
        res.setHeader(
          "Content-Disposition",
          `inline; filename="${encodedFileName}"; filename*=UTF-8''${encodedFileName}`
        );
      } else {
        // 对于其他文件，保持 attachment，强制浏览器下载
        res.setHeader(
          "Content-Disposition",
          `attachment; filename="${encodedFileName}"; filename*=UTF-8''${encodedFileName}`
        );
      }
    },
  })
);

// 【修改 4】错误处理中间件，更新提示信息
app.use((err, req, res, next) => {
  logger.error("服务器错误:", { 
    error: err.message, 
    stack: err.stack, 
    path: req.path,
    method: req.method 
  });
  
  if (err.code === "LIMIT_FILE_SIZE") {
    // 根据请求路径返回不同的错误信息
    if (req.path === "/upload/avatar") {
      return res.status(413).json({ error: "头像文件大小超过限制（最大5MB）" });
    }
    if (req.path === "/upload/public-image") {
      return res.status(413).json({ error: "图片大小超过限制（最大10MB）" });
    }
    return res.status(413).json({ error: "文件大小超过限制（最大1GB）" });
  }
  if (err.statusCode) {
    return res.status(err.statusCode).json({ error: err.message });
  }
  if (err.status) {
    return res.status(err.status).json({ error: err.message });
  }
  res.status(500).json({ error: "服务器内部错误" });
});

// 预热视频模块（检查 ffmpeg/ffprobe、创建派生目录）；失败不影响文件服务启动
initVideo().catch((err) => {
  logger.warn("视频模块初始化失败（原片仍可访问）:", { error: err.message });
});

const server = app.listen(PORT, () => {
  logger.info(`服务器启动成功`, { 
    port: PORT, 
    env: process.env.NODE_ENV || 'development',
    uploadDir: baseUploadDir 
  });
  cleanupTempFiles(); // 启动时清一次
  setInterval(cleanupTempFiles, TEMP_CLEANUP_INTERVAL_MS); // 每 6 小时
});

// 【修复 2】监听错误处理：端口占用/权限不足等给出明确提示而非静默崩溃
server.on("error", (err) => {
  if (err.code === "EADDRINUSE") {
    logger.error(`端口 ${PORT} 已被占用，请更换 PORT 后重试`);
  } else if (err.code === "EACCES") {
    logger.error(`没有权限监听端口 ${PORT}`);
  } else {
    logger.error("服务器启动失败:", { error: err.message, code: err.code });
  }
  process.exit(1);
});

// 【修复 5】优雅关闭：处理 SIGINT/SIGTERM，让进行中的请求完成
function shutdown(signal) {
  logger.info(`收到 ${signal}，正在优雅关闭...`);
  server.close(() => {
    logger.info("服务器已关闭");
    process.exit(0);
  });
  // 关闭空闲的 keep-alive 连接，避免 server.close 一直等待导致走兜底强退
  if (typeof server.closeIdleConnections === "function") {
    server.closeIdleConnections();
  }
  // 兜底：10s 内未关闭则强制退出
  setTimeout(() => {
    logger.error("优雅关闭超时，强制退出");
    process.exit(1);
  }, 10 * 1000).unref();
}

process.on("SIGINT", () => shutdown("SIGINT"));
process.on("SIGTERM", () => shutdown("SIGTERM"));
