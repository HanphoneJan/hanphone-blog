const { verifyToken } = require('../utils/token'); // 引入工具函数

/**
 * 辅助函数：从 Authorization 或 Token header 中提取纯净的 token
 * 支持格式: "Bearer xxxx", "Bearer "xxxx"", ""xxxx"", "xxxx"
 * @param {string | undefined} authHeader - 从请求头获取的原始 token 字符串
 * @returns {string | null} - 返回提取出的 token，如果无法提取则返回 null
 */
const extractToken = (authHeader) => {
  if (!authHeader) {
    return null;
  }

  // 1. 去除首尾的空格
  let token = authHeader.trim();

  // 2. 检查并移除 "Bearer" 前缀（不区分大小写）
  //    "Bearer ".length === 7
  if (token.toLowerCase().startsWith('bearer ')) {
    token = token.substring(7).trim();
  }

  // 3. 检查并移除可能包裹在 token 外层的单引号或双引号
  if ((token.startsWith('"') && token.endsWith('"')) || 
      (token.startsWith("'") && token.endsWith("'"))) {
    token = token.slice(1, -1);
  }

  // 4. 再次去除可能因移除引号后产生的空格
  return token.trim();
};

/**
 * 判断路径是否落在管理员命名空间内。
 *
 * 必须大小写无关：Express 的路由匹配默认忽略大小写，而 `req.path` 保留原始大小写。
 * 之前直接用 `req.path.startsWith('/admin/')` 判断，`/Admin/deleteUser` 能匹配到路由
 * 却匹配不到这段鉴权，等于管理员接口完全裸奔（2026-12 安全评估 C-01）。
 */
function isAdminPath(pathname) {
  const p = String(pathname || '').toLowerCase();
  return p === '/admin' || p.startsWith('/admin/');
}

/**
 * 管理员鉴权中间件（直接挂在 admin router 上，不再依赖路径字符串判断）。
 *
 * 路由级挂载是主要防线：只要请求进入了 admin router，就必须先过这一层。
 */
function requireAdmin(req, res, next) {
  const authHeader = req.headers.authorization || req.headers.token;
  const token = extractToken(authHeader);

  if (!token) {
    return res.status(401).json({ message: '未授权的请求：缺少访问令牌' });
  }

  const payload = verifyToken(token);
  if (!payload) {
    return res.status(401).json({ message: '无效的 token' });
  }

  if (payload.userType !== '1' && payload.userType !== 1) {
    return res.status(403).json({ message: '权限不足' });
  }

  req.user = payload;
  next();
}

/**
 * 请求拦截中间件
 * 1. 兜底拦截 /admin/ 路径（主防线是 requireAdmin 挂在 router 上）
 * 2. 对 /likes 等需要用户身份的路径，尝试解析 token（非强制）
 */
function interceptRequest(req, res, next) {
  const authOptionalPaths = ['/likes', '/show', '/userLikes'];
  const currentPath = req.path;
  
  // 优先从 'authorization' header 获取，其次从 'token' header 获取
  const authHeader = req.headers.authorization || req.headers.token;
  const token = extractToken(authHeader);

  // 管理员路径兜底（大小写无关）
  if (isAdminPath(currentPath)) {
    return requireAdmin(req, res, next);
  } else if (authOptionalPaths.some(path => currentPath.startsWith(path))) {
    // 对需要用户身份的路径，尝试解析 token（非强制）
    if (token) {
      const payload = verifyToken(token);
      if (payload) {
        req.user = payload;
      }
    }
    next();
  } else {
    // 其他路径，直接放行
    next();
  }
}

module.exports = { interceptRequest, requireAdmin, extractToken, isAdminPath };
