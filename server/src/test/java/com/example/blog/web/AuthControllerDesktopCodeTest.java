package com.example.blog.web;

import com.example.blog.po.Result;
import com.example.blog.po.User;
import com.example.blog.service.AuthSessionService;
import com.example.blog.service.OAuthExchangeCodeStore;
import com.example.blog.service.UserService;
import com.example.blog.util.TokenUtil;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;

import java.lang.reflect.Field;
import java.util.Date;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * 桌面 SSO：网页 access → 一次性 code → 桌面端兑换。
 *
 * 这里只测交接本身（会话创建与 code 落地），不重复测 OAuthExchangeCodeStore 的过期/单次逻辑。
 */
class AuthControllerDesktopCodeTest {

    private static final String SECRET = "unit-test-secret-for-desktop-sso-0123456789";

    private UserService userService;
    private AuthSessionService sessions;
    private OAuthExchangeCodeStore codes;
    private AuthController controller;

    @BeforeAll
    static void installSecret() throws Exception {
        // TokenUtil 的密钥 / issuer / 时长由 Spring @Value 注入；纯单元测试里手动塞进去。
        setStatic("TOKEN_SECRET", SECRET);
        setStatic("JWT_ISSUER", "junit");
        setStatic("JWT_EXPIRE_TIME", 1_800_000L);
    }

    private static void setStatic(String name, Object value) throws Exception {
        Field field = TokenUtil.class.getDeclaredField(name);
        field.setAccessible(true);
        field.set(null, value);
    }

    @BeforeEach
    void setUp() {
        userService = mock(UserService.class);
        sessions = mock(AuthSessionService.class);
        codes = new OAuthExchangeCodeStore();

        User user = new User();
        user.setId(7L);
        user.setType("2");
        user.setPasswordVersion(0);

        when(userService.findUserById(7L)).thenReturn(user);
        when(userService.clearSensitiveFields(any())).thenAnswer(inv -> inv.getArgument(0));
        when(sessions.create(any(), any(), any(), any())).thenReturn(new AuthSessionService.TokenBundle(
                "desktop-access", new Date(System.currentTimeMillis() + 1_800_000),
                "desktop-refresh", new Date(System.currentTimeMillis() + 7_776_000_000L), "sid-desktop"));

        controller = new AuthController(sessions, userService, codes);
    }

    private static MockHttpServletRequest request(String accessToken) {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", "/auth/desktop-code");
        request.setRemoteAddr("127.0.0.1");
        request.addHeader("User-Agent", "JUnit");
        if (accessToken != null) {
            request.addHeader("Authorization", "Bearer " + accessToken);
        }
        return request;
    }

    private static String accessToken() {
        User user = new User();
        user.setId(7L);
        user.setType("2");
        user.setPasswordVersion(0);
        return TokenUtil.sign(user).getToken();
    }

    @Test
    void loggedInWebSessionIssuesSingleUseCode() {
        ResponseEntity<Result<Map<String, Object>>> response =
                controller.desktopCode(Map.of("deviceName", "桌面客户端"), request(accessToken()));

        assertEquals(200, response.getStatusCode().value());
        Result<Map<String, Object>> body = response.getBody();
        assertNotNull(body);
        assertTrue(body.isFlag());
        String code = (String) body.getData().get("code");
        assertNotNull(code);
        assertFalse(code.isBlank());
        assertEquals(120, body.getData().get("expiresIn"));

        OAuthExchangeCodeStore.Payload payload = codes.consume(code);
        assertNotNull(payload, "code 必须能兑换一次");
        assertEquals(7L, payload.user().getId());
        assertEquals("desktop-access", payload.bundle().getAccessToken());
        assertEquals("desktop-refresh", payload.bundle().getRefreshToken());
        assertNull(codes.consume(code), "同一枚 code 不能兑换第二次");
    }

    @Test
    void adoptRequiresSessionBoundAndFreshAccess() {
        // M-04：没有 sid 的令牌（例如用泄露密钥手工签出来的）不能补建长期会话
        Result<Map<String, Object>> noSid = controller.adopt(Map.of(), request(accessToken()));
        assertFalse(noSid.isFlag());
        assertEquals("登录状态无效，请重新登录", noSid.getMessage());

        // 有 sid 但会话已被吊销/不存在，同样拒绝
        User user = new User();
        user.setId(7L);
        user.setType("2");
        user.setPasswordVersion(0);
        String sid = "sid-web";
        String access = TokenUtil.sign(user, sid, 0).getToken();
        when(sessions.isActiveSession(7L, sid)).thenReturn(false);
        Result<Map<String, Object>> revoked = controller.adopt(Map.of(), request(access));
        assertFalse(revoked.isFlag());
        assertEquals("登录状态无效，请重新登录", revoked.getMessage());

        // 正常路径：刚签发 + sid 有效
        when(sessions.isActiveSession(7L, sid)).thenReturn(true);
        Result<Map<String, Object>> ok = controller.adopt(Map.of(), request(access));
        assertTrue(ok.isFlag());
        assertEquals("desktop-access", ok.getData().get("token"));
    }

    @Test
    void missingOrInvalidAccessIs401() {
        ResponseEntity<Result<Map<String, Object>>> withoutToken = controller.desktopCode(Map.of(), request(null));
        assertEquals(401, withoutToken.getStatusCode().value());
        assertFalse(withoutToken.getBody().isFlag());

        ResponseEntity<Result<Map<String, Object>>> withFake = controller.desktopCode(Map.of(), request("fake"));
        assertEquals(401, withFake.getStatusCode().value());
        assertEquals("请先在网页登录", withFake.getBody().getMessage());
    }
}
