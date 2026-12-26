export const UPLOAD_QUOTA_WINDOW_MS = 60 * 60 * 1000; // 1 小时
export const MAX_UPLOADS_PER_WINDOW = 30;
export const DAILY_BYTES_LIMIT = 200 * 1024 * 1024; // 200MB / 24h

interface UsageEntry {
  ts: number;
  bytes: number;
}

/** 进程内上传配额：够用且零额外依赖；重启清零 */
export class UploadQuota {
  private usage = new Map<number, UsageEntry[]>();

  private prune(userId: number, now: number): UsageEntry[] {
    const list = (this.usage.get(userId) || []).filter(
      (entry) => now - entry.ts < 24 * 60 * 60 * 1000
    );
    if (list.length === 0) {
      this.usage.delete(userId);
    } else {
      this.usage.set(userId, list);
    }
    return list;
  }

  /** 返回错误信息；允许上传时返回 null */
  check(userId: number, now: number = Date.now()): string | null {
    const list = this.prune(userId, now);
    const recent = list.filter((e) => now - e.ts < UPLOAD_QUOTA_WINDOW_MS);
    if (recent.length >= MAX_UPLOADS_PER_WINDOW) {
      return '上传过于频繁，请稍后再试';
    }
    const usedBytes = list.reduce((sum, e) => sum + e.bytes, 0);
    if (usedBytes >= DAILY_BYTES_LIMIT) {
      return '今日上传容量已用完，请明天再试';
    }
    return null;
  }

  record(userId: number, bytes: number, now: number = Date.now()): void {
    const list = this.prune(userId, now);
    list.push({ ts: now, bytes });
    this.usage.set(userId, list);
  }

  reset(): void {
    this.usage.clear();
  }
}

export const uploadQuota = new UploadQuota();
