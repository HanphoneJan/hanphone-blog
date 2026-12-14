package com.example.blog.interceptor;

import com.auth0.jwt.JWT;
import com.auth0.jwt.algorithms.Algorithm;
import com.example.blog.po.User;
import com.example.blog.service.PasswordVersionService;
import com.example.blog.util.TokenUtil;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import java.lang.reflect.Field;
import java.time.Instant;
import java.util.Date;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * 后台令牌校验回归（2026-12 安全评估 C-00 / L-05）。
 *
 * 盯住三件事：
 * 1. 没有 `pwdv` claim 的令牌一律拒绝（否则用泄露密钥手工签的令牌能进后台）；
 * 2. 用户已删除时令牌立即失效（旧实现把「查不到用户」当成版本 0）；
 * 3. 密码版本不一致时令牌失效。
 */
class TokenInterceptorSecurityTest {

    private static final String SECRET = "unit-test-secret-for-interceptor-0123456789";
    private static final String ISSUER = "junit";

    private PasswordVersionService passwordVersionService;
    private TokenInterceptor interceptor;

    @BeforeAll
    static void installSecret() throws Exception {
        setStatic("TOKEN_SECRET", SECRET);
        setStatic("JWT_ISSUER", ISSUER);
        setStatic("JWT_EXPIRE_TIME", 1_800_000L);
    }

    private static void setStatic(String name, Object value) throws Exception {
        Field field = TokenUtil.class.getDeclaredField(name);
        field.setAccessible(true);
        field.set(null, value);
    }

    @BeforeEach
    void setUp() {
        passwordVersionService = mock(PasswordVersionService.class);
        interceptor = new TokenInterceptor(passwordVersionService);
    }

    private static MockHttpServletRequest requestWith(String token) {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/admin/getBlogCount");
        request.setRemoteAddr("127.0.0.1");
        if (token != null) {
            request.addHeader("token", token);
        }
        return request;
    }

    private static String tokenFor(User user) {
        return TokenUtil.sign(user).getToken();
    }

    /** 等价于「知道密钥、手工签一枚不带 pwdv 的令牌」 */
    private static String forgedWithoutPwdv() {
        return JWT.create()
                .withIssuer(ISSUER)
                .withClaim("userId", "7")
                .withClaim("userType", "1")
                .withExpiresAt(Date.from(Instant.now().plusSeconds(3600)))
                .sign(Algorithm.HMAC256(SECRET));
    }

    private static User user(long id) {
        User user = new User();
        user.setId(id);
        user.setType("1");
        user.setPasswordVersion(0);
        return user;
    }

    @Test
    void validTokenPasses() throws Exception {
        when(passwordVersionService.current(7L)).thenReturn(0);
        MockHttpServletResponse response = new MockHttpServletResponse();

        assertTrue(interceptor.preHandle(requestWith(tokenFor(user(7L))), response, new Object()));
        assertEquals(200, response.getStatus());
    }

    @Test
    void tokenWithoutPwdvIsRejected() throws Exception {
        MockHttpServletResponse response = new MockHttpServletResponse();

        assertFalse(interceptor.preHandle(requestWith(forgedWithoutPwdv()), response, new Object()));
        assertEquals(401, response.getStatus());
        assertTrue(response.getContentAsString().contains("SESSION_REVOKED"));
    }

    @Test
    void deletedUserIsRejected() throws Exception {
        when(passwordVersionService.current(7L)).thenReturn(null);
        MockHttpServletResponse response = new MockHttpServletResponse();

        assertFalse(interceptor.preHandle(requestWith(tokenFor(user(7L))), response, new Object()));
        assertEquals(401, response.getStatus());
        assertTrue(response.getContentAsString().contains("SESSION_REVOKED"));
        verify(passwordVersionService).current(7L);
    }

    @Test
    void passwordVersionMismatchIsRejected() throws Exception {
        when(passwordVersionService.current(7L)).thenReturn(3);
        MockHttpServletResponse response = new MockHttpServletResponse();

        assertFalse(interceptor.preHandle(requestWith(tokenFor(user(7L))), response, new Object()));
        assertEquals(401, response.getStatus());
    }

    @Test
    void emptyTokenIsRejected() throws Exception {
        MockHttpServletResponse response = new MockHttpServletResponse();

        assertFalse(interceptor.preHandle(requestWith(null), response, new Object()));
        assertEquals(400, response.getStatus());
    }
}
