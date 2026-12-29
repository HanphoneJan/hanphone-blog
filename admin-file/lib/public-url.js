/**
 * 对外文件域的唯一配置入口。
 *
 * 生产环境必须在 .env 配置 PUBLIC_FILE_BASE_URL（如 https://file.hanphone.cn），
 * 本地开发未配置时回退到 admin-file 自身端口，不再硬编码历史文件域。
 */
const DEFAULT_PUBLIC_FILE_BASE_URL = 'http://localhost:4000';

function getPublicFileBaseUrl() {
  const raw = (process.env.PUBLIC_FILE_BASE_URL || DEFAULT_PUBLIC_FILE_BASE_URL).trim();
  return raw.replace(/\/+$/, '');
}

/** 相对 uploads 的已编码路径 → 对外绝对 URL */
function publicFileUrl(encodedPath) {
  const path = String(encodedPath || '').replace(/^\/+/, '');
  return `${getPublicFileBaseUrl()}/${path}`;
}

module.exports = {
  DEFAULT_PUBLIC_FILE_BASE_URL,
  getPublicFileBaseUrl,
  publicFileUrl,
};
