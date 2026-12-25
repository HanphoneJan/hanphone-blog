import crypto from 'node:crypto';

export interface IceServer {
  urls: string | string[];
  username?: string;
  credential?: string;
}

export interface IceConfigResponse {
  iceServers: IceServer[];
  ttl: number;
}

const DEFAULT_TTL_SECONDS = 3600;

/**
 * 生成前端使用的 ICE 配置。
 *
 * TURN 使用 coturn REST API 的短时效凭证：
 *   username = <过期时间戳>:<userId>
 *   credential = base64(HMAC-SHA1(static-auth-secret, username))
 * 静态密钥只存在服务端，不下发客户端。
 */
export function buildIceConfig(userId: number, nowSeconds = Math.floor(Date.now() / 1000)): IceConfigResponse {
  const host = (process.env.TURN_HOST || '').trim();
  const port = Number(process.env.TURN_PORT || 3478) || 3478;
  const tlsPort = Number(process.env.TURN_TLS_PORT || 5349) || 5349;
  const tlsEnabled = (process.env.TURN_TLS_ENABLED || 'true').trim().toLowerCase() !== 'false';
  const secret = (process.env.TURN_AUTH_SECRET || '').trim();
  const ttlRaw = Number(process.env.TURN_TTL_SECONDS || DEFAULT_TTL_SECONDS);
  const ttl = Number.isFinite(ttlRaw) && ttlRaw > 0 ? Math.floor(ttlRaw) : DEFAULT_TTL_SECONDS;

  if (!host) {
    return {
      // 国内可用的公共 STUN 兜底（Google STUN 在部分国内网络不可达）
      iceServers: [
        { urls: ['stun:stun.chat.bilibili.com:3478'] },
        { urls: ['stun:stun.miwifi.com:3478'] },
        { urls: ['stun:stun.l.google.com:19302'] },
      ],
      ttl,
    };
  }

  const iceServers: IceServer[] = [
    { urls: [`stun:${host}:${port}`] },
  ];

  if (secret) {
    const username = `${nowSeconds + ttl}:${userId}`;
    const credential = crypto.createHmac('sha1', secret).update(username).digest('base64');
    const urls = [
      `turn:${host}:${port}?transport=udp`,
      `turn:${host}:${port}?transport=tcp`,
    ];
    if (tlsEnabled) {
      urls.push(`turns:${host}:${tlsPort}?transport=tcp`);
    }
    iceServers.push({
      urls,
      username,
      credential,
    });
  }

  return { iceServers, ttl };
}
