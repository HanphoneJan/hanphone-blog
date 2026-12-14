import path from 'node:path';

function int(name: string, fallback: number): number {
  const raw = process.env[name];
  if (!raw) return fallback;
  const n = Number(raw);
  return Number.isFinite(n) ? n : fallback;
}

export const env = {
  port: int('PORT', 5051),
  databaseUrl:
    process.env.DATABASE_URL ??
    'postgres://judge:judge@127.0.0.1:5433/judge',
  goJudgeUrl: process.env.GO_JUDGE_URL ?? 'http://127.0.0.1:5050',
  goJudgeToken: process.env.GO_JUDGE_TOKEN ?? '',
  /**
   * 判题解释器。文档站的题解以 Python 3.9 为下限，生产必须显式指向 3.9；
   * 本地 Docker 里 `python3` 就是 3.9。不要在这里猜版本。
   */
  pythonBin: process.env.PYTHON_BIN ?? 'python3',
  adminToken: process.env.ADMIN_TOKEN ?? '',
  /**
   * /v1/health 是否回显判题器版本、队列长度等细节。
   * 默认关闭：这些信息省不了攻击者多少事，但能把「用的是哪个版本、有没有已知漏洞」
   * 直接告诉对方（2026-12 安全评估 I-01）。需要排障时临时设 HEALTH_DETAIL=true。
   */
  healthDetail: (process.env.HEALTH_DETAIL ?? 'false').toLowerCase() === 'true',
  allowedOrigins: (process.env.ALLOWED_ORIGINS ?? 'http://localhost:3001')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean),
  maxQueue: int('MAX_QUEUE', 30),
  maxSourceBytes: int('MAX_SOURCE_BYTES', 65536),
  maxStdinBytes: int('MAX_STDIN_BYTES', 65536),
  maxOutputBytes: int('MAX_OUTPUT_BYTES', 65536),
  submissionsPerMinute: int('SUBMISSIONS_PER_MINUTE', 3),
  submissionsPerDay: int('SUBMISSIONS_PER_DAY', 30),
  runsPerMinute: int('RUNS_PER_MINUTE', 6),
  sourceRetentionDays: int('SOURCE_RETENTION_DAYS', 7),
  dataDir: path.resolve(process.cwd(), process.env.DATA_DIR ?? './data/problems'),
};
