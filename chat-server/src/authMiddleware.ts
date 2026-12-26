import { Request, Response } from 'express';
import { AuthService } from './authService.js';
import { PostgresService } from './postgresService.js';
import { User } from './types.js';

export function parseBearerToken(req: Request): string | null {
  const header = req.headers.authorization;
  if (!header) return null;
  const match = /^Bearer\s+(.+)$/i.exec(header.trim());
  return match ? match[1].trim() : null;
}

/** 校验 token 并取用户（与 authenticateUser 同一套严格校验） */
export async function resolveUserFromToken(token: string): Promise<User | null> {
  const payload = await AuthService.verifyTokenStrict(token);
  if (!payload) return null;
  const userId = parseInt(payload.userId, 10);
  if (isNaN(userId)) return null;
  return PostgresService.getUserById(userId);
}

export async function authenticateUser(req: Request, res: Response, next: Function) {
  try {
    const token = parseBearerToken(req);
    if (!token) {
      return res.status(401).json({ success: false, message: '缺少认证令牌' });
    }

    const payload = await AuthService.verifyTokenStrict(token);
    if (!payload) {
      return res.status(401).json({ success: false, message: '无效的认证令牌' });
    }

    const userId = parseInt(payload.userId, 10);
    if (isNaN(userId)) {
      return res.status(400).json({ success: false, message: '无效的用户ID' });
    }

    const user = await PostgresService.getUserById(userId);
    if (!user) {
      return res.status(401).json({ success: false, message: '用户不存在' });
    }

    (req as any).user = user;
    next();
  } catch (error) {
    console.error('认证错误:', error);
    res.status(500).json({ success: false, message: '服务器内部错误' });
  }
}
