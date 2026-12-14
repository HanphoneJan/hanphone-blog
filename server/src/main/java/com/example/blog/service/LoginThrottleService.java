package com.example.blog.service;

import org.springframework.data.redis.core.RedisTemplate;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.util.Locale;

/**
 * 登录失败节流（按用户名维度）。
 *
 * 只靠 IP 限流挡不住「分布式换 IP 撞一个已知用户名」，所以这里再按用户名记失败次数：
 * 15 分钟内失败 10 次即锁定该用户名一段时间，成功登录清零。
 *
 * 计数放在 Redis（key 带 TTL），进程重启/多实例都不会失效。
 */
@Service
public class LoginThrottleService {

    private static final int MAX_FAILURES = 10;
    private static final Duration WINDOW = Duration.ofMinutes(15);

    private final RedisTemplate<String, String> redisTemplate;

    public LoginThrottleService(RedisTemplate<String, String> redisTemplate) {
        this.redisTemplate = redisTemplate;
    }

    private String key(String username) {
        return "rl:login:user:" + username.trim().toLowerCase(Locale.ROOT);
    }

    /** 该用户名是否已被锁定 */
    public boolean isBlocked(String username) {
        if (username == null || username.isBlank()) {
            return false;
        }
        try {
            String value = redisTemplate.opsForValue().get(key(username));
            return value != null && Integer.parseInt(value) >= MAX_FAILURES;
        } catch (Exception e) {
            // Redis 异常不阻断登录（与 PublicWriteRateLimitFilter 一致）
            return false;
        }
    }

    /** 记一次失败；返回是否已触发锁定 */
    public boolean recordFailure(String username) {
        if (username == null || username.isBlank()) {
            return false;
        }
        try {
            String k = key(username);
            Long count = redisTemplate.opsForValue().increment(k);
            if (count != null && count == 1) {
                redisTemplate.expire(k, WINDOW);
            }
            return count != null && count >= MAX_FAILURES;
        } catch (Exception e) {
            return false;
        }
    }

    /** 登录成功后清空失败计数 */
    public void reset(String username) {
        if (username == null || username.isBlank()) {
            return;
        }
        try {
            redisTemplate.delete(key(username));
        } catch (Exception ignored) {
            // 忽略：清不掉最多多锁一会儿
        }
    }
}
