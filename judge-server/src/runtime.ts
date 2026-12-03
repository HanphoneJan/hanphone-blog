import {execFileSync} from 'node:child_process';
import {env} from './env.js';

/**
 * 判题解释器的实际版本，给 `/v1/health` 和启动日志用。
 *
 * 只在这里跑一次 `python -V`。生产把 `PYTHON_BIN` 指向 3.9，版本对不上时
 * 健康检查里能直接看见，不用翻 systemd 日志或登录服务器猜。
 */
let cached: string | null = null;

export function pythonVersion(): string {
  if (cached !== null) {
    return cached;
  }
  try {
    cached = execFileSync(
      env.pythonBin,
      ['-c', 'import sys; print(sys.version.split()[0])'],
      {encoding: 'utf8', timeout: 5000},
    ).trim();
  } catch {
    cached = 'unknown';
  }
  return cached;
}
