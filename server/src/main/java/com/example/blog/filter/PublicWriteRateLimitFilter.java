package com.example.blog.filter;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import com.example.blog.util.ClientIpUtil;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.redis.core.RedisTemplate;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.time.Duration;

/**
 * 写接口速率限制（公开接口的兜底防线）。
 *
 * 2026-12 安全评估 M-02/M-03/L-06：原来的实现是「白名单式」——只有列出来的路径才限流，
 * 于是登录、发验证码、搜索热词这些真正会被爆破/刷量的接口默认不限流，新增写接口也默认不限流。
 * 现在反过来：所有公开的 POST/DELETE 默认限流，个别敏感接口再收紧。
 */
@Component
public class PublicWriteRateLimitFilter extends OncePerRequestFilter {

    private static final Logger logger = LoggerFactory.getLogger(PublicWriteRateLimitFilter.class);

    /** 默认额度：每分钟每 IP 每个接口（同 IP 的多个接口各自独立计数） */
    private static final int DEFAULT_LIMIT = 120;

    private static final int LOGIN_LIMIT = 10;
    private static final int CAPTCHA_LIMIT = 5;
    private static final int SEARCH_KEYWORD_LIMIT = 15;
    private static final int INTERACTION_LIMIT = 10;

    private final RedisTemplate<String, String> redisTemplate;

    public PublicWriteRateLimitFilter(RedisTemplate<String, String> redisTemplate) {
        this.redisTemplate = redisTemplate;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String method = request.getMethod();
        if (!"POST".equals(method) && !"DELETE".equals(method)) {
            return true;
        }
        String uri = request.getRequestURI();
        // 管理端与内部服务调用是已鉴权的批量操作，另有审计；不在这里按 IP 掐流量
        return uri.startsWith("/admin/") || uri.startsWith("/internal/");
    }

    private int limitFor(String uri) {
        if (uri.matches("^/login$")) {
            return LOGIN_LIMIT;
        }
        if (uri.matches("^/user/sendCaptcha$")) {
            return CAPTCHA_LIMIT;
        }
        if (uri.matches("^/search/keyword$")) {
            return SEARCH_KEYWORD_LIMIT;
        }
        if (uri.matches("^/auth/refresh$")
                || uri.matches("^/blog/\\d+/like$")
                || uri.matches("^/comments$")
                || uri.matches("^/comments/\\d+$")
                || uri.matches("^/messages$")
                || uri.matches("^/messages/\\d+$")
                || uri.matches("^/essays/\\d+/like$")
                || uri.matches("^/essays/\\d+/comments$")
                || uri.matches("^/essays/comments/\\d+$")) {
            return INTERACTION_LIMIT;
        }
        return DEFAULT_LIMIT;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        try {
            String ip = ClientIpUtil.getClientIp(request);
            String uri = request.getRequestURI();
            String normalizedUri = uri.replaceAll("/\\d+", "/{id}");
            int limit = limitFor(uri);
            String key = "rl:write:" + ip + ":" + normalizedUri;
            Long count = redisTemplate.opsForValue().increment(key);
            if (count != null && count == 1) {
                redisTemplate.expire(key, Duration.ofMinutes(1));
            }
            if (count != null && count > limit) {
                response.setStatus(429);
                response.setContentType("application/json;charset=UTF-8");
                response.getWriter().write("{\"flag\":false,\"code\":429,\"message\":\"操作过于频繁，请稍后再试\"}");
                response.getWriter().flush();
                return;
            }
        } catch (Exception e) {
            // Redis 异常时放行，避免限流组件拖垮正常写请求
            logger.warn("限流检查失败，放行请求: " + e.getMessage());
        }
        chain.doFilter(request, response);
    }
}
