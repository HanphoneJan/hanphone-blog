/**
 * 客户端乐观消息去重：
 * 发送方为每条消息生成 clientTempId；超时重试复用同一个 id 时，服务端直接重发
 * 已保存的消息回执，不再重复落库。仅保存最近 10 分钟、单进程内存足够。
 */
const TTL_MS = 10 * 60 * 1000;
const MAX_ENTRIES = 5000;

const recent = new Map<string, { message: unknown; expiresAt: number }>();

export function normalizeClientTempId(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const value = raw.trim();
  if (!value || value.length > 128) return null;
  return value;
}

function prune(now: number) {
  if (recent.size <= MAX_ENTRIES) return;
  for (const [key, entry] of recent) {
    if (entry.expiresAt <= now) recent.delete(key);
  }
  while (recent.size > MAX_ENTRIES) {
    const oldest = recent.keys().next().value;
    if (oldest === undefined) break;
    recent.delete(oldest);
  }
}

export function rememberMessage(ownerKey: string, clientTempId: string, message: unknown) {
  const now = Date.now();
  prune(now);
  recent.set(`${ownerKey}:${clientTempId}`, { message, expiresAt: now + TTL_MS });
}

export function recallMessage(ownerKey: string, clientTempId: string): unknown | null {
  const key = `${ownerKey}:${clientTempId}`;
  const entry = recent.get(key);
  if (!entry) return null;
  if (entry.expiresAt <= Date.now()) {
    recent.delete(key);
    return null;
  }
  return entry.message;
}
