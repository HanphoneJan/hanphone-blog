package com.example.blog.util;

import com.auth0.jwt.JWT;
import com.auth0.jwt.algorithms.Algorithm;
import com.example.blog.po.User;
import com.auth0.jwt.JWTVerifier;
import com.auth0.jwt.interfaces.DecodedJWT;
import lombok.Getter;
import org.apache.commons.logging.Log;
import org.apache.commons.logging.LogFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import jakarta.annotation.PostConstruct;
import java.util.Date;

@Component // 添加 @Component，让 Spring 管理这个类
public class TokenUtil {

    // 变量不再直接设为 static，先用实例变量接收 @Value 注入的值
    @Value("${TOKEN_SECRET}")
    private String tokenSecretConfig;

    @Value("${JWT_ISSUER:auth0}")
    private String jwtIssuerConfig;

    @Value("${JWT_EXPIRE_TIME:604800000}") // 默认值建议直接写毫秒数，或者稍后处理转换
    private String jwtExpireTimeConfig;

    // 定义实际的静态变量供 static 方法使用
    private static String TOKEN_SECRET;
    private static String JWT_ISSUER;
    private static long JWT_EXPIRE_TIME;

    private static final Log log = LogFactory.getLog(TokenUtil.class);

    // 4. 使用 @PostConstruct，在依赖注入完成后执行，将实例变量的值赋给静态变量
    @PostConstruct
    public void init() {
        if (this.tokenSecretConfig == null || this.tokenSecretConfig.trim().length() < 32) {
            // 弱密钥 = 可离线伪造任意管理员令牌（2026-12 安全评估 C-00：8 位口令被直接猜中）。
            // 宁可起不来，也不要带着可爆破的密钥上线。
            throw new IllegalStateException(
                    "TOKEN_SECRET 缺失或过短（至少 32 字符）。生成方式：openssl rand -base64 48");
        }
        TOKEN_SECRET = this.tokenSecretConfig.trim();
        JWT_ISSUER = this.jwtIssuerConfig.trim();
        JWT_EXPIRE_TIME = Long.parseLong(this.jwtExpireTimeConfig.trim());
    }

    /**
     * 签名生成
     */
    @Getter
    public static class TokenInfo {
        private final String token;
        private final Date expireTime;

        public TokenInfo(String token, Date expireTime) {
            this.token = token;
            this.expireTime = expireTime;
        }
    }

    public static TokenInfo sign(User user) {
        int pwdv = user.getPasswordVersion() == null ? 0 : user.getPasswordVersion();
        return sign(user, null, pwdv);
    }

    /**
     * 签发 access token。
     *
     * @param sid   会话 id（长期登录用；老调用方传 null 时不写该 claim）
     * @param pwdv  密码版本，改密码后旧 token 立即失效（见 TokenInterceptor）
     */
    public static TokenInfo sign(User user, String sid, int pwdv) {
        try {
            Date issuedAt = new Date();
            Date expiresAt = new Date(issuedAt.getTime() + JWT_EXPIRE_TIME);
            var builder = JWT.create()
                    .withIssuer(JWT_ISSUER)
                    // iat 必须显式写入：auth0 的 JWTCreator 不会自动加，
                    // 而「刚签发的 access 才能 adopt」依赖它（M-04）。
                    .withIssuedAt(issuedAt)
                    .withClaim("userId", user.getId().toString())
                    .withClaim("userType", user.getType())
                    .withClaim("pwdv", pwdv)
                    .withExpiresAt(expiresAt);
            if (sid != null) {
                builder.withClaim("sid", sid);
            }
            String token = builder.sign(Algorithm.HMAC256(TOKEN_SECRET));
            return new TokenInfo(token, expiresAt);
        } catch (Exception e) {
            log.error("生成Token失败", e);
            return null;
        }
    }

    /** 会话 id；老 token（升级前签发）没有这个 claim，返回 null */
    public static String getSid(String token) {
        try {
            DecodedJWT jwt = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build().verify(token);
            return jwt.getClaim("sid").asString();
        } catch (Exception e) {
            return null;
        }
    }

    /** 密码版本；老 token 没有该 claim，返回 null。调用方应把 null 视为无效令牌。 */
    public static Integer getPasswordVersion(String token) {
        try {
            DecodedJWT jwt = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build().verify(token);
            return jwt.getClaim("pwdv").asInt();
        } catch (Exception e) {
            return null;
        }
    }

    /** 签发时间；用于限制「刚签发的 access 才能换取会话」这类短窗口操作 */
    public static Date getIssuedAt(String token) {
        try {
            DecodedJWT jwt = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build().verify(token);
            return jwt.getIssuedAt();
        } catch (Exception e) {
            return null;
        }
    }

    /**
     * 签名验证
     */
    public static boolean verify(String token) {
        try {
            JWTVerifier verifier = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build();
            DecodedJWT jwt = verifier.verify(token);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * 管理员认证
     */
    public static boolean adminVerify(String token) {
        try {
            // 建议：这里也统一使用 JWT_ISSUER 变量，而不是硬编码 "auth0"
            JWTVerifier verifier = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build();
            DecodedJWT jwt = verifier.verify(token);
            return "1".equals(jwt.getClaim("userType").asString());
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * 获取 token 中的用户 ID
     */
    public static Long getUserId(String token) {
        try {
            JWTVerifier verifier = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build();
            DecodedJWT jwt = verifier.verify(token);
            return Long.parseLong(jwt.getClaim("userId").asString());
        } catch (Exception e) {
            return null;
        }
    }

    /**
     * 获取 token 中的用户类型
     */
    public static String getUserType(String token) {
        try {
            JWTVerifier verifier = JWT.require(Algorithm.HMAC256(TOKEN_SECRET)).withIssuer(JWT_ISSUER).build();
            DecodedJWT jwt = verifier.verify(token);
            return jwt.getClaim("userType").asString();
        } catch (Exception e) {
            return null;
        }
    }

    /**
     * 验证是否为本人或管理员
     */
    public static boolean verifyAccess(String token, Long targetUserId) {
        try {
            Long currentUserId = getUserId(token);
            String userType = getUserType(token);
            return currentUserId != null && (currentUserId.equals(targetUserId) || "1".equals(userType));
        } catch (Exception e) {
            return false;
        }
    }
}