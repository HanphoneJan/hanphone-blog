package com.example.blog.web;

import com.auth0.jwt.JWT;
import com.auth0.jwt.algorithms.Algorithm;
import com.auth0.jwt.interfaces.DecodedJWT;
import com.example.blog.po.User;
import com.example.blog.service.LoginThrottleService;
import com.example.blog.service.OidcKeyService;
import com.example.blog.service.UserService;
import jakarta.servlet.http.Cookie;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Built-in OIDC provider: discovery, login form, authorization code + PKCE,
 * RS256 ID token, userinfo, and security-negative paths.
 */
class OidcControllerTest {

    private static final String ISSUER = "https://hanphone.cn/api/oidc";
    private static final String CLIENT_ID = "server-ops-agent";
    private static final String CLIENT_SECRET = "unit-test-oidc-client-secret";
    private static final String REDIRECT_URI = "https://ops.hanphone.cn/console/oidc/callback";
    private static final String VERIFIER = "verifier-0123456789-abcdefghijklmnopqrstuvwxyz-ABCDEFG";
    private static final String CHALLENGE = b64url(sha256(VERIFIER));

    private UserService userService;
    private LoginThrottleService throttle;
    private OidcKeyService keyService;
    private OidcController controller;
    private User admin;
    private User normal;

    @BeforeEach
    void setUp() {
        userService = mock(UserService.class);
        throttle = mock(LoginThrottleService.class);
        keyService = new OidcKeyService("", "unit-kid");
        admin = new User();
        admin.setId(7L);
        admin.setUsername("admin");
        admin.setNickname("管理员");
        admin.setEmail("admin@example.com");
        admin.setType("1");
        admin.setPasswordVersion(0);
        normal = new User();
        normal.setId(8L);
        normal.setUsername("alice");
        normal.setNickname("Alice");
        normal.setEmail("alice@example.com");
        normal.setType("0");
        normal.setPasswordVersion(0);
        when(userService.findUserById(7L)).thenReturn(admin);
        when(userService.findUserById(8L)).thenReturn(normal);
        controller = new OidcController(
                userService, throttle, keyService,
                ISSUER, CLIENT_ID, CLIENT_SECRET, REDIRECT_URI,
                300, 300, 43200, "/api/oidc", true,
                "unit-test-token-secret-0123456789abcdef");
    }

    @Test
    void discoveryAndJwksExposeExpectedEndpointsAndKey() {
        Map<String, Object> doc = controller.discovery();
        assertEquals(ISSUER, doc.get("issuer"));
        assertEquals(ISSUER + "/authorize", doc.get("authorization_endpoint"));
        assertEquals(ISSUER + "/token", doc.get("token_endpoint"));
        assertEquals(ISSUER + "/jwks", doc.get("jwks_uri"));
        assertEquals(ISSUER + "/userinfo", doc.get("userinfo_endpoint"));
        assertEquals(List.of("code"), doc.get("response_types_supported"));
        assertEquals(List.of("RS256"), doc.get("id_token_signing_alg_values_supported"));
        assertEquals(List.of("S256"), doc.get("code_challenge_methods_supported"));

        Map<String, Object> jwks = controller.jwks();
        @SuppressWarnings("unchecked")
        List<Map<String, Object>> keys = (List<Map<String, Object>>) jwks.get("keys");
        assertEquals(1, keys.size());
        assertEquals("RSA", keys.get(0).get("kty"));
        assertEquals("unit-kid", keys.get(0).get("kid"));
        assertEquals("RS256", keys.get(0).get("alg"));
        assertNotNull(keys.get(0).get("n"));
        assertNotNull(keys.get(0).get("e"));
    }

    @Test
    void authorizeRejectsInvalidClientRedirectScopeAndPkce() {
        assertEquals(400, controller.authorizeGet(authGet(baseParams("bad-client", REDIRECT_URI)), null)
                .getStatusCode().value());
        assertEquals(400, controller.authorizeGet(authGet(baseParams(CLIENT_ID, "https://evil.example/callback")), null)
                .getStatusCode().value());
        Map<String, String> badResponse = baseParams(CLIENT_ID, REDIRECT_URI);
        badResponse.put("response_type", "token");
        assertEquals(400, controller.authorizeGet(authGet(badResponse), null).getStatusCode().value());
        Map<String, String> badScope = baseParams(CLIENT_ID, REDIRECT_URI);
        badScope.put("scope", "profile email");
        assertEquals(400, controller.authorizeGet(authGet(badScope), null).getStatusCode().value());
        Map<String, String> badPkce = baseParams(CLIENT_ID, REDIRECT_URI);
        badPkce.put("code_challenge_method", "plain");
        assertEquals(400, controller.authorizeGet(authGet(badPkce), null).getStatusCode().value());
    }

    @Test
    void loginFormPostIssuesCodeAndPkceTokenReturnsVerifiableIdToken() throws Exception {
        ResponseEntity<String> page = controller.authorizeGet(authGet(baseParams(CLIENT_ID, REDIRECT_URI)), null);
        assertEquals(200, page.getStatusCode().value());
        assertTrue(page.getBody().contains("name=\"state\" value=\"state-123\""));
        assertTrue(page.getBody().contains("name=\"code_challenge\""));
        assertTrue(page.getBody().contains("<form method=\"post\""));

        when(userService.checkUser("admin", "pw", true)).thenReturn(admin);
        MockHttpServletRequest post = authPost(baseParams(CLIENT_ID, REDIRECT_URI));
        post.addParameter("username", "admin");
        post.addParameter("password", "pw");
        ResponseEntity<String> login = controller.authorizePost(post, null);
        assertEquals(302, login.getStatusCode().value());
        String location = login.getHeaders().getFirst("Location");
        assertNotNull(location);
        assertTrue(location.startsWith(REDIRECT_URI + "?code="));
        assertTrue(location.contains("&state=state-123"));
        String setCookie = login.getHeaders().getFirst("Set-Cookie");
        assertNotNull(setCookie);
        assertTrue(setCookie.contains("hp_oidc_session="));
        assertTrue(setCookie.contains("HttpOnly"));
        assertTrue(setCookie.contains("Secure"));
        assertTrue(setCookie.contains("SameSite=Lax"));
        assertTrue(setCookie.contains("Path=/api/oidc"));
        verify(throttle).reset("admin");

        String code = location.substring(location.indexOf("code=") + 5, location.indexOf("&state="));
        Map<String, String> form = new LinkedHashMap<>();
        form.put("grant_type", "authorization_code");
        form.put("code", code);
        form.put("redirect_uri", REDIRECT_URI);
        form.put("code_verifier", VERIFIER);
        String basic = "Basic " + Base64.getEncoder().encodeToString((CLIENT_ID + ":" + CLIENT_SECRET)
                .getBytes(StandardCharsets.UTF_8));
        ResponseEntity<Map<String, Object>> tokenResp = controller.token(form, basic);
        assertEquals(200, tokenResp.getStatusCode().value());
        String idToken = (String) tokenResp.getBody().get("id_token");
        assertNotNull(idToken);
        DecodedJWT jwt = JWT.require(Algorithm.RSA256(keyService.getPublicKey(), null))
                .withIssuer(ISSUER).withAudience(CLIENT_ID).build().verify(idToken);
        assertEquals("7", jwt.getSubject());
        assertEquals("nonce-123", jwt.getClaim("nonce").asString());
        assertEquals("admin", jwt.getClaim("preferred_username").asString());
        assertEquals("管理员", jwt.getClaim("name").asString());
        assertEquals("admin@example.com", jwt.getClaim("email").asString());
        assertEquals(List.of("ops-admins"), jwt.getClaim("groups").asList(String.class));
        assertNotNull(jwt.getExpiresAt());
        assertEquals("unit-kid", JWT.decode(idToken).getKeyId());

        String accessToken = (String) tokenResp.getBody().get("access_token");
        ResponseEntity<Map<String, Object>> userinfo = controller.userinfo("Bearer " + accessToken);
        assertEquals(200, userinfo.getStatusCode().value());
        assertEquals("admin", userinfo.getBody().get("preferred_username"));
        assertEquals(List.of("ops-admins"), userinfo.getBody().get("groups"));
        assertEquals(401, controller.userinfo("Bearer " + accessToken).getStatusCode().value());
        assertEquals(401, controller.userinfo(null).getStatusCode().value());

        // Authorization code is single-use.
        ResponseEntity<Map<String, Object>> replay = controller.token(form, basic);
        assertEquals(400, replay.getStatusCode().value());
        assertEquals("invalid_grant", replay.getBody().get("error"));
    }


    @Test
    void additionalClientHasIsolatedRedirectsAndAudience() throws Exception {
        String hubClient = "knowledge-hub";
        String hubSecret = "unit-test-hub-secret-0123456789";
        String hubRedirect = "https://memory.hanphone.cn/api/v1/auth/oidc/callback";
        OidcController multi = new OidcController(
                userService, throttle, keyService,
                ISSUER, CLIENT_ID, CLIENT_SECRET, REDIRECT_URI,
                300, 300, 43200, "/api/oidc", true,
                "unit-test-token-secret-0123456789abcdef",
                hubClient + "|" + hubSecret + "|" + hubRedirect);

        // knowledge-hub 可以用自己的 redirect_uri；不能借用另一个客户端的回调
        assertEquals(200, multi.authorizeGet(authGet(baseParams(hubClient, hubRedirect)), null)
                .getStatusCode().value());
        assertEquals(400, multi.authorizeGet(authGet(baseParams(hubClient, REDIRECT_URI)), null)
                .getStatusCode().value());
        assertEquals(400, multi.authorizeGet(authGet(baseParams(CLIENT_ID, hubRedirect)), null)
                .getStatusCode().value());

        when(userService.checkUser("admin", "pw", true)).thenReturn(admin);
        MockHttpServletRequest post = authPost(baseParams(hubClient, hubRedirect));
        post.addParameter("username", "admin");
        post.addParameter("password", "pw");
        ResponseEntity<String> login = multi.authorizePost(post, null);
        assertEquals(302, login.getStatusCode().value());
        String location = login.getHeaders().getFirst("Location");
        assertNotNull(location);
        assertTrue(location.startsWith(hubRedirect + "?code="));
        String code = location.substring(location.indexOf("code=") + 5, location.indexOf("&state="));

        // 先用一个独立授权码验证「别的客户端拿到的 code 不能兑换」（该尝试会消费掉 code）
        MockHttpServletRequest post2 = authPost(baseParams(hubClient, hubRedirect));
        post2.addParameter("username", "admin");
        post2.addParameter("password", "pw");
        ResponseEntity<String> login2 = multi.authorizePost(post2, null);
        String location2 = login2.getHeaders().getFirst("Location");
        assertNotNull(location2);
        String code2 = location2.substring(location2.indexOf("code=") + 5, location2.indexOf("&state="));
        Map<String, String> wrongForm = new LinkedHashMap<>();
        wrongForm.put("grant_type", "authorization_code");
        wrongForm.put("code", code2);
        wrongForm.put("redirect_uri", hubRedirect);
        wrongForm.put("code_verifier", VERIFIER);
        String hubBasic = "Basic " + Base64.getEncoder().encodeToString((hubClient + ":" + hubSecret)
                .getBytes(StandardCharsets.UTF_8));
        String otherBasic = "Basic " + Base64.getEncoder().encodeToString((CLIENT_ID + ":" + CLIENT_SECRET)
                .getBytes(StandardCharsets.UTF_8));
        assertEquals(400, multi.token(wrongForm, otherBasic).getStatusCode().value());

        Map<String, String> form = new LinkedHashMap<>();
        form.put("grant_type", "authorization_code");
        form.put("code", code);
        form.put("redirect_uri", hubRedirect);
        form.put("code_verifier", VERIFIER);
        ResponseEntity<Map<String, Object>> ok = multi.token(form, hubBasic);
        assertEquals(200, ok.getStatusCode().value());
        DecodedJWT jwt = JWT.require(Algorithm.RSA256(keyService.getPublicKey(), null))
                .withIssuer(ISSUER).withAudience(hubClient).build()
                .verify((String) ok.getBody().get("id_token"));
        assertEquals("7", jwt.getSubject());
    }

    @Test
    void tokenRejectsWrongSecretRedirectVerifierAndNormalUserGetsViewerGroup() throws Exception {
        String code1 = issueCodeWithPassword("admin", admin);
        Map<String, String> form = tokenForm(code1, VERIFIER);
        String wrongBasic = "Basic " + Base64.getEncoder().encodeToString((CLIENT_ID + ":wrong")
                .getBytes(StandardCharsets.UTF_8));
        ResponseEntity<Map<String, Object>> badClient = controller.token(form, wrongBasic);
        assertEquals(401, badClient.getStatusCode().value());
        assertEquals("invalid_client", badClient.getBody().get("error"));

        String code2 = issueCodeWithPassword("admin", admin);
        ResponseEntity<Map<String, Object>> badVerifier = controller.token(tokenForm(code2, "wrong-verifier"),
                basicAuth());
        assertEquals(400, badVerifier.getStatusCode().value());
        assertEquals("invalid_grant", badVerifier.getBody().get("error"));

        String code3 = issueCodeWithPassword("admin", admin);
        Map<String, String> wrongRedirect = tokenForm(code3, VERIFIER);
        wrongRedirect.put("redirect_uri", "https://ops.hanphone.cn/");
        ResponseEntity<Map<String, Object>> badRedirect = controller.token(wrongRedirect, basicAuth());
        assertEquals(400, badRedirect.getStatusCode().value());
        assertEquals("invalid_grant", badRedirect.getBody().get("error"));

        when(userService.checkUser("alice", "pw", true)).thenReturn(normal);
        String code4 = issueCodeWithPassword("alice", normal);
        ResponseEntity<Map<String, Object>> ok = controller.token(tokenForm(code4, VERIFIER), basicAuth());
        assertEquals(200, ok.getStatusCode().value());
        DecodedJWT jwt = JWT.require(Algorithm.RSA256(keyService.getPublicKey(), null))
                .withIssuer(ISSUER).withAudience(CLIENT_ID).build()
                .verify((String) ok.getBody().get("id_token"));
        assertEquals("8", jwt.getSubject());
        assertEquals(List.of("ops-users"), jwt.getClaim("groups").asList(String.class));
    }

    @Test
    void sessionCookieAllowsSsoAndIsInvalidatedByPasswordChange() {
        when(userService.checkUser("admin", "pw", true)).thenReturn(admin);
        MockHttpServletRequest post = authPost(baseParams(CLIENT_ID, REDIRECT_URI));
        post.addParameter("username", "admin");
        post.addParameter("password", "pw");
        ResponseEntity<String> login = controller.authorizePost(post, null);
        String setCookie = login.getHeaders().getFirst("Set-Cookie");
        String cookieValue = setCookie.substring("hp_oidc_session=".length(), setCookie.indexOf(';'));

        MockHttpServletRequest next = authGet(baseParams(CLIENT_ID, REDIRECT_URI));
        next.setCookies(new Cookie("hp_oidc_session", cookieValue));
        ResponseEntity<String> sso = controller.authorizeGet(next, cookieValue);
        assertEquals(302, sso.getStatusCode().value());
        assertTrue(sso.getHeaders().getFirst("Location").startsWith(REDIRECT_URI + "?code="));

        admin.setPasswordVersion(1);
        ResponseEntity<String> afterChange = controller.authorizeGet(next, cookieValue);
        assertEquals(200, afterChange.getStatusCode().value());
        assertTrue(afterChange.getBody().contains("name=\"password\""));
    }

    @Test
    void wrongPasswordAndLockedUserShowLoginForm() {
        when(userService.checkUser("admin", "bad", true)).thenReturn(null);
        MockHttpServletRequest post = authPost(baseParams(CLIENT_ID, REDIRECT_URI));
        post.addParameter("username", "admin");
        post.addParameter("password", "bad");
        ResponseEntity<String> failed = controller.authorizePost(post, null);
        assertEquals(401, failed.getStatusCode().value());
        assertTrue(failed.getBody().contains("用户名或密码错误"));
        verify(throttle).recordFailure("admin");

        when(throttle.isBlocked("admin")).thenReturn(true);
        MockHttpServletRequest locked = authPost(baseParams(CLIENT_ID, REDIRECT_URI));
        locked.addParameter("username", "admin");
        locked.addParameter("password", "pw");
        ResponseEntity<String> blocked = controller.authorizePost(locked, null);
        assertEquals(429, blocked.getStatusCode().value());
        assertTrue(blocked.getBody().contains("尝试过于频繁"));
        verify(userService, never()).checkUser("admin", "pw", true);
    }

    @Test
    void htmlEscapesUsernameAndStateParams() {
        Map<String, String> params = baseParams(CLIENT_ID, REDIRECT_URI);
        params.put("state", "\"><script>alert(1)</script>");
        ResponseEntity<String> page = controller.authorizeGet(authGet(params), null);
        assertEquals(200, page.getStatusCode().value());
        assertFalse(page.getBody().contains("<script>alert(1)</script>"));
        assertTrue(page.getBody().contains("&lt;script&gt;"));
    }

    private String issueCodeWithPassword(String username, User user) {
        when(userService.checkUser(username, "pw", true)).thenReturn(user);
        MockHttpServletRequest post = authPost(baseParams(CLIENT_ID, REDIRECT_URI));
        post.addParameter("username", username);
        post.addParameter("password", "pw");
        ResponseEntity<String> login = controller.authorizePost(post, null);
        assertEquals(302, login.getStatusCode().value());
        String location = login.getHeaders().getFirst("Location");
        int start = location.indexOf("code=") + 5;
        int end = location.indexOf("&state=");
        return location.substring(start, end);
    }

    private Map<String, String> tokenForm(String code, String verifier) {
        Map<String, String> form = new LinkedHashMap<>();
        form.put("grant_type", "authorization_code");
        form.put("code", code);
        form.put("redirect_uri", REDIRECT_URI);
        form.put("code_verifier", verifier);
        return form;
    }

    private String basicAuth() {
        return "Basic " + Base64.getEncoder().encodeToString((CLIENT_ID + ":" + CLIENT_SECRET)
                .getBytes(StandardCharsets.UTF_8));
    }

    private Map<String, String> baseParams(String clientId, String redirectUri) {
        Map<String, String> params = new LinkedHashMap<>();
        params.put("client_id", clientId);
        params.put("redirect_uri", redirectUri);
        params.put("response_type", "code");
        params.put("scope", "openid profile email");
        params.put("state", "state-123");
        params.put("nonce", "nonce-123");
        params.put("code_challenge", CHALLENGE);
        params.put("code_challenge_method", "S256");
        return params;
    }

    private MockHttpServletRequest authGet(Map<String, String> params) {
        MockHttpServletRequest req = new MockHttpServletRequest("GET", "/oidc/authorize");
        params.forEach(req::addParameter);
        return req;
    }

    private MockHttpServletRequest authPost(Map<String, String> params) {
        MockHttpServletRequest req = new MockHttpServletRequest("POST", "/oidc/authorize");
        params.forEach(req::addParameter);
        return req;
    }

    private static byte[] sha256(String text) {
        try {
            return MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8));
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    private static String b64url(byte[] bytes) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }
}
