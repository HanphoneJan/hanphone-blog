import jwt from 'jsonwebtoken';
import { getPasswordVersion } from './blogApiClient.js';

/** 密码版本缓存：60 秒内不重复请求 blog */
const PWDV_CACHE_TTL_MS = 60_000;
const pwVersionCache = new Map<number, { version: number; at: number }>();

async function currentPasswordVersion(userId: number): Promise<number | null> {
  const cached = pwVersionCache.get(userId);
  if (cached && Date.now() - cached.at < PWDV_CACHE_TTL_MS) {
    return cached.version;
  }
  const version = await getPasswordVersion(userId);
  if (version === null) return cached ? cached.version : null;
  pwVersionCache.set(userId, { version, at: Date.now() });
  if (pwVersionCache.size > 5000) {
    const oldest = pwVersionCache.keys().next().value;
    if (oldest !== undefined) pwVersionCache.delete(oldest);
  }
  return version;
}
// JWT配置（依赖 .env 已在 server.ts 入口处加载）
const JWT_SECRET = process.env.JWT_SECRET as string;
if (!JWT_SECRET) {
  throw new Error('JWT_SECRET environment variable is required');
}
const JWT_ISSUER = process.env.JWT_ISSUER || 'auth0';
const JWT_EXPIRES_IN = '7d';

// 认证服务类
export class AuthService {
  // 生成JWT令牌
  static createToken(userId: number, userType: string): string {
    return jwt.sign(
      { userId, userType },
      JWT_SECRET,
      {
        issuer: JWT_ISSUER,
        expiresIn: JWT_EXPIRES_IN,
        algorithm: 'HS256'
      }
    );
  }

  // 验证JWT令牌
  static verifyToken(token: string): { userId: string; userType: string } | null {
    try {
      return jwt.verify(
        token,
        JWT_SECRET,
        {
          issuer: JWT_ISSUER,
          algorithms: ['HS256']
        }
      ) as unknown as { userId: string; userType: string };
    } catch (error) {
      console.error('验证Token失败', error);
      return null;
    }
  }

  /**
   * 严格校验：签名之外还要核对 `pwdv`（密码版本）。
   *
   * 改密码后 blog 会把 passwordVersion +1，旧 access 在自然过期前（默认 30 分钟）
   * 本来还能连 socket/REST —— 这里补上版本比对，让旧令牌立刻失效（L-04）。
   *
   * 版本号带 60 秒缓存：socket 重连很频繁，不能每次都打 blog。
   * 取不到版本号时放行（可用性优先：blog 临时不可用不应该把所有人踢下线），
   * 但令牌里没有 `pwdv` claim 的一律拒绝（伪造/历史令牌）。
   */
  static async verifyTokenStrict(
    token: string
  ): Promise<{ userId: string; userType: string } | null> {
    const payload = this.verifyToken(token) as (Record<string, unknown> & {
      userId: string;
      userType: string;
    }) | null;
    if (!payload) return null;

    const tokenPwdv = payload.pwdv;
    if (typeof tokenPwdv !== 'number') {
      console.warn('令牌缺少 pwdv claim，拒绝');
      return null;
    }

    const userId = parseInt(payload.userId, 10);
    if (isNaN(userId)) return null;

    const current = await currentPasswordVersion(userId);
    if (current === null) return payload; // blog 不可达：放行，避免整站聊天不可用
    if (current !== tokenPwdv) {
      console.warn(`令牌密码版本过期 userId=${userId} token=${tokenPwdv} current=${current}`);
      return null;
    }
    return payload;
  }

  // 根据Token获取用户ID
  static getUserIdFromToken(token: string): number | null {
    const payload = this.verifyToken(token);
    return payload ? parseInt(payload.userId, 10) : null;
  }

  // 检查是否是管理员
  static isAdmin(token: string): boolean {
    const payload = this.verifyToken(token);
    return payload ? payload.userType === '1' : false;
  }

  // 检查是否是普通用户
  static isUser(token: string): boolean {
    const payload = this.verifyToken(token);
    return payload ? payload.userType === '0' : false;
  }
}
