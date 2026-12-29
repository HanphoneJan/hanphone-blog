package com.example.blog.web;

import com.example.blog.po.User;
import com.example.blog.service.LoginThrottleService;
import com.example.blog.service.OidcKeyService;
import com.example.blog.service.UserService;
import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseCookie;
import org.springframework.http.ResponseEntity;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.CookieValue;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.util.HtmlUtils;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Built-in OpenID Connect provider for first-party clients (server-ops-agent, knowledge-hub, ...).
 *
 * <p>Supports Authorization Code + PKCE (S256) with:
 * {@code /.well-known/openid-configuration}, {@code /jwks}, {@code /authorize} (login form),
 * {@code /token} (Basic or form client auth), {@code /userinfo}.
 * All endpoints are mounted under {@code /oidc} in Spring and publicly under
 * {@code https://hanphone.cn/api/oidc} through nginx; the configured issuer must match the public URL.
 */
@RestController
@RequestMapping("/oidc")
public class OidcController {

    private static final Logger log = LoggerFactory.getLogger(OidcController.class);
    private static final String SESSION_COOKIE = "hp_oidc_session";
    private static final String GROUP_ADMIN = "ops-admins";
    private static final String GROUP_USER = "ops-users";
    private static final MediaType HTML_UTF8 = new MediaType("text", "html", StandardCharsets.UTF_8);

    private final UserService userService;
    private final LoginThrottleService loginThrottleService;
    private final OidcKeyService keyService;
    private final String issuer;
    private final Map<String, ClientConfig> clients;
    private final long codeTtlSeconds;
    private final long tokenTtlSeconds;
    private final long sessionTtlSeconds;
    private final String cookiePath;
    private final boolean cookieSecure;
    private final byte[] sessionSecret;
    private final SecureRandom random = new SecureRandom();
    private final Map<String, AuthCode> authCodes = new ConcurrentHashMap<>();
    private final Map<String, AccessEntry> accessTokens = new ConcurrentHashMap<>();

    public OidcController(
            UserService userService,
            LoginThrottleService loginThrottleService,
            OidcKeyService keyService,
            String issuer,
            String clientId,
            String clientSecret,
            String redirectUris,
            long codeTtlSeconds,
            long tokenTtlSeconds,
            long sessionTtlSeconds,
            String cookiePath,
            boolean cookieSecure,
            String tokenSecret) {
        this(userService, loginThrottleService, keyService, issuer, clientId, clientSecret,
                redirectUris, codeTtlSeconds, tokenTtlSeconds, sessionTtlSeconds, cookiePath,
                cookieSecure, tokenSecret, "");
    }

    @Autowired
    public OidcController(
            UserService userService,
            LoginThrottleService loginThrottleService,
            OidcKeyService keyService,
            @Value("${OIDC_ISSUER:${app.api-legacy-url:http://localhost:8090/api}/oidc}") String issuer,
            @Value("${OIDC_CLIENT_ID:server-ops-agent}") String clientId,
            @Value("${OIDC_CLIENT_SECRET:}") String clientSecret,
            @Value("${OIDC_REDIRECT_URIS:${app.ops-url:http://localhost:3000}/console/oidc/callback}") String redirectUris,
            @Value("${OIDC_AUTH_CODE_TTL_SECONDS:300}") long codeTtlSeconds,
            @Value("${OIDC_TOKEN_TTL_SECONDS:300}") long tokenTtlSeconds,
            @Value("${OIDC_SESSION_TTL_SECONDS:43200}") long sessionTtlSeconds,
            @Value("${OIDC_COOKIE_PATH:/api/oidc}") String cookiePath,
            @Value("${OIDC_COOKIE_SECURE:true}") boolean cookieSecure,
            @Value("${TOKEN_SECRET:}") String tokenSecret,
            @Value("${OIDC_CLIENTS:}") String extraClients) {
        this.userService = userService;
        this.loginThrottleService = loginThrottleService;
        this.keyService = keyService;
        this.issuer = stripTrailingSlash(issuer);
        this.clients = buildClients(clientId, clientSecret, redirectUris, extraClients);
        this.codeTtlSeconds = Math.max(30, codeTtlSeconds);
        this.tokenTtlSeconds = Math.max(60, tokenTtlSeconds);
        this.sessionTtlSeconds = Math.max(300, sessionTtlSeconds);
        this.cookiePath = StringUtils.hasText(cookiePath) ? cookiePath.trim() : "/api/oidc";
        this.cookieSecure = cookieSecure;
        try {
            this.sessionSecret = MessageDigest.getInstance("SHA-256")
                    .digest(("blog-oidc-session|" + (tokenSecret == null ? "" : tokenSecret))
                            .getBytes(StandardCharsets.UTF_8));
        } catch (Exception e) {
            throw new IllegalStateException("init OIDC session secret failed", e);
        }
    }

    // ------------------------------------------------------------------ discovery / jwks / userinfo

    @GetMapping(value = "/.well-known/openid-configuration", produces = MediaType.APPLICATION_JSON_VALUE)
    public Map<String, Object> discovery() {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("issuer", issuer);
        out.put("authorization_endpoint", issuer + "/authorize");
        out.put("token_endpoint", issuer + "/token");
        out.put("userinfo_endpoint", issuer + "/userinfo");
        out.put("jwks_uri", issuer + "/jwks");
        out.put("response_types_supported", List.of("code"));
        out.put("grant_types_supported", List.of("authorization_code"));
        out.put("subject_types_supported", List.of("public"));
        out.put("id_token_signing_alg_values_supported", List.of("RS256"));
        out.put("scopes_supported", List.of("openid", "profile", "email"));
        out.put("token_endpoint_auth_methods_supported", List.of("client_secret_basic", "client_secret_post"));
        out.put("code_challenge_methods_supported", List.of("S256"));
        out.put("claims_supported", List.of(
                "sub", "iss", "aud", "exp", "iat", "auth_time", "nonce",
                "preferred_username", "name", "email", "groups"));
        return out;
    }

    @GetMapping(value = "/jwks", produces = MediaType.APPLICATION_JSON_VALUE)
    public Map<String, Object> jwks() {
        return keyService.jwks();
    }

    @GetMapping(value = "/userinfo", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Map<String, Object>> userinfo(
            @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String authorization) {
        String token = bearerToken(authorization);
        if (token == null) {
            return unauthorized("invalid_token", "缺少 access token");
        }
        cleanup(System.currentTimeMillis());
        AccessEntry entry = accessTokens.remove(token);
        if (entry == null || entry.expiresAt < System.currentTimeMillis()) {
            return unauthorized("invalid_token", "access token 无效或已过期");
        }
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .body(entry.claims);
    }

    // ------------------------------------------------------------------ authorize

    @GetMapping(value = "/authorize", produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> authorizeGet(
            HttpServletRequest request,
            @CookieValue(value = SESSION_COOKIE, required = false) String sessionCookie) {
        AuthParams params;
        try {
            params = validateAuthParams(request);
        } catch (IllegalArgumentException e) {
            return html(HttpStatus.BAD_REQUEST, renderErrorPage(e.getMessage()));
        }
        User user = userFromSessionCookie(sessionCookie, System.currentTimeMillis());
        if (user != null) {
            return redirectWithCode(params, user, System.currentTimeMillis(), null);
        }
        return html(HttpStatus.OK, renderLoginPage(params, null, ""));
    }

    @PostMapping(value = "/authorize", produces = MediaType.TEXT_HTML_VALUE)
    public ResponseEntity<String> authorizePost(
            HttpServletRequest request,
            @CookieValue(value = SESSION_COOKIE, required = false) String sessionCookie) {
        AuthParams params;
        try {
            params = validateAuthParams(request);
        } catch (IllegalArgumentException e) {
            return html(HttpStatus.BAD_REQUEST, renderErrorPage(e.getMessage()));
        }
        String username = trimToEmpty(request.getParameter("username"));
        String password = request.getParameter("password") == null ? "" : request.getParameter("password");
        if (username.isEmpty() || password.isEmpty()) {
            return html(HttpStatus.UNAUTHORIZED, renderLoginPage(params, "请输入用户名和密码", username));
        }
        if (loginThrottleService.isBlocked(username)) {
            return html(HttpStatus.TOO_MANY_REQUESTS, renderLoginPage(params, "尝试过于频繁，请 15 分钟后再试", username));
        }
        User user;
        try {
            // 新客户端/本表单直接提交明文口令：plainHint=true，兼容密码哈希升级。
            user = userService.checkUser(username, password, true);
        } catch (RuntimeException e) {
            log.warn("oidc login failed to verify user: {}", e.getClass().getSimpleName());
            return html(HttpStatus.SERVICE_UNAVAILABLE, renderErrorPage("登录服务暂不可用，请稍后重试"));
        }
        if (user == null) {
            loginThrottleService.recordFailure(username);
            return html(HttpStatus.UNAUTHORIZED, renderLoginPage(params, "用户名或密码错误", username));
        }
        loginThrottleService.reset(username);
        long now = System.currentTimeMillis();
        ResponseCookie cookie = buildSessionCookie(user, now);
        return redirectWithCode(params, user, now, cookie);
    }

    private AuthParams validateAuthParams(HttpServletRequest request) {
        String client = trimToEmpty(request.getParameter("client_id"));
        String redirectUri = trimToEmpty(request.getParameter("redirect_uri"));
        String responseType = trimToEmpty(request.getParameter("response_type"));
        String scope = trimToEmpty(request.getParameter("scope"));
        String state = trimToEmpty(request.getParameter("state"));
        String nonce = trimToEmpty(request.getParameter("nonce"));
        String challenge = trimToEmpty(request.getParameter("code_challenge"));
        String method = trimToEmpty(request.getParameter("code_challenge_method"));

        ClientConfig clientConfig = clients.get(client);
        if (clientConfig == null || !constantEquals(client, clientConfig.clientId)) {
            throw new IllegalArgumentException("未知的 client_id");
        }
        if (!clientConfig.redirectUris.contains(redirectUri)) {
            throw new IllegalArgumentException("redirect_uri 未注册");
        }
        if (!"code".equals(responseType)) {
            throw new IllegalArgumentException("仅支持 response_type=code");
        }
        Set<String> scopes = new LinkedHashSet<>(Arrays.asList(scope.split("\\s+")));
        if (!scopes.contains("openid")) {
            throw new IllegalArgumentException("scope 必须包含 openid");
        }
        if (state.isEmpty()) {
            throw new IllegalArgumentException("缺少 state");
        }
        if (nonce.isEmpty()) {
            throw new IllegalArgumentException("缺少 nonce");
        }
        if (!"S256".equals(method)) {
            throw new IllegalArgumentException("仅支持 code_challenge_method=S256");
        }
        if (!challenge.matches("^[A-Za-z0-9_-]{43,128}$")) {
            throw new IllegalArgumentException("code_challenge 非法");
        }
        return new AuthParams(client, redirectUri, responseType, scope, state, nonce, challenge, method);
    }

    private ResponseEntity<String> redirectWithCode(AuthParams params, User user, long now, ResponseCookie cookie) {
        cleanup(now);
        String code = randomToken(32);
        int pwdv = user.getPasswordVersion() == null ? 0 : user.getPasswordVersion();
        authCodes.put(code, new AuthCode(
                user.getId(), pwdv, params.clientId, params.redirectUri, params.nonce,
                params.codeChallenge, params.scope, now / 1000, now + codeTtlSeconds * 1000));
        String sep = params.redirectUri.contains("?") ? "&" : "?";
        String location = params.redirectUri + sep
                + "code=" + urlEncode(code) + "&state=" + urlEncode(params.state);
        ResponseEntity.BodyBuilder builder = ResponseEntity.status(HttpStatus.FOUND)
                .header(HttpHeaders.LOCATION, location)
                .cacheControl(CacheControl.noStore());
        if (cookie != null) {
            builder.header(HttpHeaders.SET_COOKIE, cookie.toString());
        }
        return builder.body("");
    }

    // ------------------------------------------------------------------ token

    @PostMapping(value = "/token", consumes = MediaType.APPLICATION_FORM_URLENCODED_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Map<String, Object>> token(
            @RequestParam Map<String, String> form,
            @RequestHeader(value = HttpHeaders.AUTHORIZATION, required = false) String authorization) {
        String basicClient = null;
        String basicSecret = null;
        if (authorization != null && authorization.regionMatches(true, 0, "Basic ", 0, 6)) {
            try {
                String decoded = new String(Base64.getDecoder().decode(authorization.substring(6).trim()),
                        StandardCharsets.UTF_8);
                int idx = decoded.indexOf(':');
                if (idx > 0) {
                    basicClient = URLDecoderHolder.decode(decoded.substring(0, idx));
                    basicSecret = URLDecoderHolder.decode(decoded.substring(idx + 1));
                }
            } catch (Exception e) {
                basicClient = null;
                basicSecret = null;
            }
        }
        String cid = basicClient != null ? basicClient : trimToEmpty(form.get("client_id"));
        String csec = basicSecret != null ? basicSecret : (form.get("client_secret") == null ? "" : form.get("client_secret"));
        ClientConfig clientConfig = clients.get(cid);
        if (clientConfig == null || !constantEquals(cid, clientConfig.clientId)
                || !constantEquals(csec, clientConfig.clientSecret)) {
            return oauthError(HttpStatus.UNAUTHORIZED, "invalid_client", "客户端认证失败");
        }
        if (!"authorization_code".equals(trimToEmpty(form.get("grant_type")))) {
            return oauthError(HttpStatus.BAD_REQUEST, "unsupported_grant_type", "仅支持 authorization_code");
        }
        String code = trimToEmpty(form.get("code"));
        String redirectUri = trimToEmpty(form.get("redirect_uri"));
        String verifier = trimToEmpty(form.get("code_verifier"));
        long now = System.currentTimeMillis();
        cleanup(now);
        AuthCode authCode = code.isEmpty() ? null : authCodes.remove(code);
        if (authCode == null || now > authCode.expiresAt) {
            return oauthError(HttpStatus.BAD_REQUEST, "invalid_grant", "授权码无效或已过期");
        }
        if (!constantEquals(cid, authCode.clientId)) {
            return oauthError(HttpStatus.BAD_REQUEST, "invalid_grant", "授权码不属于该客户端");
        }
        if (!constantEquals(redirectUri, authCode.redirectUri)) {
            return oauthError(HttpStatus.BAD_REQUEST, "invalid_grant", "redirect_uri 不匹配");
        }
        if (verifier.isEmpty() || !constantEquals(b64(sha256(verifier)), authCode.codeChallenge)) {
            return oauthError(HttpStatus.BAD_REQUEST, "invalid_grant", "PKCE 校验失败");
        }
        User user = userService.findUserById(authCode.userId);
        if (user == null) {
            return oauthError(HttpStatus.BAD_REQUEST, "invalid_grant", "用户不存在");
        }
        int currentPwdv = user.getPasswordVersion() == null ? 0 : user.getPasswordVersion();
        if (currentPwdv != authCode.pwdVersion) {
            return oauthError(HttpStatus.BAD_REQUEST, "invalid_grant", "用户凭据已变更");
        }

        long nowSec = now / 1000;
        List<String> groups = groupsFor(user);
        Map<String, Object> claims = new LinkedHashMap<>();
        claims.put("iss", issuer);
        claims.put("aud", authCode.clientId);
        claims.put("sub", String.valueOf(user.getId()));
        claims.put("iat", nowSec);
        claims.put("exp", nowSec + tokenTtlSeconds);
        claims.put("auth_time", authCode.authTime);
        claims.put("nonce", authCode.nonce);
        claims.put("preferred_username", user.getUsername());
        String displayName = StringUtils.hasText(user.getNickname()) ? user.getNickname() : user.getUsername();
        claims.put("name", displayName);
        if (StringUtils.hasText(user.getEmail())) {
            claims.put("email", user.getEmail());
        }
        claims.put("groups", groups);
        String idToken = keyService.signJwt(claims);

        Map<String, Object> userinfo = new LinkedHashMap<>();
        userinfo.put("sub", claims.get("sub"));
        userinfo.put("preferred_username", claims.get("preferred_username"));
        userinfo.put("name", claims.get("name"));
        if (claims.containsKey("email")) {
            userinfo.put("email", claims.get("email"));
        }
        userinfo.put("groups", groups);
        String accessToken = randomToken(32);
        accessTokens.put(accessToken, new AccessEntry(
                new LinkedHashMap<>(userinfo), now + tokenTtlSeconds * 1000));

        Map<String, Object> out = new LinkedHashMap<>();
        out.put("access_token", accessToken);
        out.put("token_type", "Bearer");
        out.put("expires_in", tokenTtlSeconds);
        out.put("id_token", idToken);
        out.put("scope", authCode.scope);
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .header(HttpHeaders.PRAGMA, "no-cache")
                .body(out);
    }

    // ------------------------------------------------------------------ session cookie

    private ResponseCookie buildSessionCookie(User user, long now) {
        int pwdv = user.getPasswordVersion() == null ? 0 : user.getPasswordVersion();
        long exp = now / 1000 + sessionTtlSeconds;
        String payload = user.getId() + "." + pwdv + "." + exp;
        String token = payload + "." + b64(hmac(payload));
        return ResponseCookie.from(SESSION_COOKIE, token)
                .path(cookiePath)
                .maxAge(sessionTtlSeconds)
                .httpOnly(true)
                .secure(cookieSecure)
                .sameSite("Lax")
                .build();
    }

    private User userFromSessionCookie(String token, long nowMs) {
        if (!StringUtils.hasText(token)) {
            return null;
        }
        try {
            String[] parts = token.split("\\.");
            if (parts.length != 4) {
                return null;
            }
            long uid = Long.parseLong(parts[0]);
            int pwdv = Integer.parseInt(parts[1]);
            long exp = Long.parseLong(parts[2]);
            if (exp <= nowMs / 1000) {
                return null;
            }
            byte[] expected = hmac(parts[0] + "." + parts[1] + "." + parts[2]);
            byte[] supplied = Base64.getUrlDecoder().decode(parts[3]);
            if (!MessageDigest.isEqual(expected, supplied)) {
                return null;
            }
            User user = userService.findUserById(uid);
            if (user == null) {
                return null;
            }
            int current = user.getPasswordVersion() == null ? 0 : user.getPasswordVersion();
            return current == pwdv ? user : null;
        } catch (Exception e) {
            return null;
        }
    }

    private byte[] hmac(String payload) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(sessionSecret, "HmacSHA256"));
            return mac.doFinal(payload.getBytes(StandardCharsets.UTF_8));
        } catch (Exception e) {
            throw new IllegalStateException("hmac failed", e);
        }
    }

    // ------------------------------------------------------------------ rendering & helpers

    private ResponseEntity<String> html(HttpStatus status, String body) {
        return ResponseEntity.status(status)
                .contentType(HTML_UTF8)
                .cacheControl(CacheControl.noStore())
                .header("Pragma", "no-cache")
                .body(body);
    }

    private String renderLoginPage(AuthParams p, String error, String username) {
        StringBuilder sb = new StringBuilder();
        sb.append("<!doctype html><html lang=\"zh-CN\"><head><meta charset=\"utf-8\">")
                .append("<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">")
                .append("<title>登录 · 寒枫博客</title>")
                .append("<style>body{margin:0;background:#f6f6f6;color:#1f2328;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI','PingFang SC','Microsoft YaHei',sans-serif}")
                .append(".wrap{min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;box-sizing:border-box}")
                .append(".card{width:100%;max-width:380px;background:#fff;border:1px solid #e5e7eb;border-radius:16px;padding:28px;box-shadow:0 8px 30px rgba(0,0,0,.05)}")
                .append("h1{font-size:20px;margin:0 0 6px}.sub{color:#6b7280;font-size:13px;margin:0 0 18px}")
                .append("label{display:block;font-size:13px;margin:12px 0 6px;color:#374151}")
                .append("input[type=text],input[type=password]{width:100%;box-sizing:border-box;height:42px;border:1px solid #d1d5db;border-radius:10px;padding:0 12px;font-size:15px;outline:none}")
                .append("input[type=text]:focus,input[type=password]:focus{border-color:#2563eb;box-shadow:0 0 0 3px rgba(37,99,235,.12)}")
                .append("button{width:100%;margin-top:18px;height:42px;border:0;border-radius:10px;background:#2563eb;color:#fff;font-size:15px;cursor:pointer}")
                .append("button:hover{background:#1d4ed8}.err{margin:0 0 12px;padding:10px 12px;border-radius:10px;background:#fef2f2;color:#b91c1c;font-size:13px}")
                .append(".foot{margin-top:16px;color:#9ca3af;font-size:12px;line-height:1.6}</style></head><body>")
                .append("<div class=\"wrap\"><div class=\"card\"><h1>使用博客账号登录</h1>")
                .append("<p class=\"sub\">授权 <strong>").append(escapeHtml(clientDisplayName(p.clientId)))
                .append("</strong> 使用你的寒枫博客身份</p>");
        if (error != null && !error.isEmpty()) {
            sb.append("<p class=\"err\">").append(escapeHtml(error)).append("</p>");
        }
        sb.append("<form method=\"post\" action=\"\" autocomplete=\"off\">")
                .append(hidden("client_id", p.clientId))
                .append(hidden("redirect_uri", p.redirectUri))
                .append(hidden("response_type", p.responseType))
                .append(hidden("scope", p.scope))
                .append(hidden("state", p.state))
                .append(hidden("nonce", p.nonce))
                .append(hidden("code_challenge", p.codeChallenge))
                .append(hidden("code_challenge_method", p.codeChallengeMethod))
                .append("<label for=\"username\">用户名或邮箱</label>")
                .append("<input id=\"username\" name=\"username\" type=\"text\" required autofocus maxlength=\"254\" autocomplete=\"username\" value=\"")
                .append(escapeHtml(username == null ? "" : username)).append("\">")
                .append("<label for=\"password\">密码</label>")
                .append("<input id=\"password\" name=\"password\" type=\"password\" required maxlength=\"256\" autocomplete=\"current-password\">")
                .append("<button type=\"submit\">登录并授权</button></form>")
                .append("<p class=\"foot\">登录后会回到授权请求。</p>")
                .append("</div></div></body></html>");
        return sb.toString();
    }

    private static Map<String, ClientConfig> buildClients(
            String clientId, String clientSecret, String redirectUris, String extraClients) {
        Map<String, ClientConfig> out = new LinkedHashMap<>();
        addClient(out, clientId, clientSecret, parseRedirectUris(redirectUris));
        if (extraClients != null) {
            for (String raw : extraClients.split(";")) {
                String entry = raw.trim();
                if (entry.isEmpty()) {
                    continue;
                }
                String[] parts = entry.split("\\|", -1);
                if (parts.length != 3) {
                    throw new IllegalArgumentException(
                            "OIDC_CLIENTS 条目格式应为 client_id|client_secret|redirect_uri[,redirect_uri]");
                }
                addClient(out, parts[0].trim(), parts[1].trim(), parseRedirectUris(parts[2]));
            }
        }
        return Map.copyOf(out);
    }

    private static void addClient(Map<String, ClientConfig> out, String clientId,
                                  String clientSecret, Set<String> redirectUris) {
        String id = trimToEmpty(clientId);
        String secret = clientSecret == null ? "" : clientSecret;
        if (id.isEmpty() || secret.isEmpty() || redirectUris.isEmpty()) {
            return;
        }
        if (out.containsKey(id)) {
            throw new IllegalArgumentException("OIDC 客户端 client_id 重复: " + id);
        }
        out.put(id, new ClientConfig(id, secret, Set.copyOf(redirectUris)));
    }

    private static Set<String> parseRedirectUris(String redirectUris) {
        Set<String> uris = new LinkedHashSet<>();
        if (redirectUris != null) {
            for (String raw : redirectUris.split(",")) {
                String u = raw.trim();
                if (!u.isEmpty()) {
                    uris.add(u);
                }
            }
        }
        return uris;
    }

    private static String clientDisplayName(String clientId) {
        if ("knowledge-hub".equals(clientId)) {
            return "Knowledge Hub";
        }
        if ("server-ops-agent".equals(clientId)) {
            return "server-ops-agent";
        }
        return clientId;
    }

    private String renderErrorPage(String message) {
        return "<!doctype html><html lang=\"zh-CN\"><head><meta charset=\"utf-8\"><title>OIDC 请求无效</title></head>"
                + "<body style=\"font-family:sans-serif;padding:32px\"><h1>OIDC 请求无效</h1><p>"
                + escapeHtml(message == null ? "请求无效" : message) + "</p></body></html>";
    }

    private static String hidden(String name, String value) {
        return "<input type=\"hidden\" name=\"" + escapeHtml(name) + "\" value=\"" + escapeHtml(value) + "\">";
    }

    private static String escapeHtml(String value) {
        return HtmlUtils.htmlEscape(value == null ? "" : value, "UTF-8");
    }

    private static List<String> groupsFor(User user) {
        return "1".equals(user.getType()) ? List.of(GROUP_ADMIN) : List.of(GROUP_USER);
    }

    private ResponseEntity<Map<String, Object>> oauthError(HttpStatus status, String error, String description) {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("error", error);
        out.put("error_description", description);
        return ResponseEntity.status(status)
                .cacheControl(CacheControl.noStore())
                .body(out);
    }

    private ResponseEntity<Map<String, Object>> unauthorized(String error, String description) {
        ResponseEntity<Map<String, Object>> base = oauthError(HttpStatus.UNAUTHORIZED, error, description);
        return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                .header(HttpHeaders.WWW_AUTHENTICATE, "Bearer error=\"" + error + "\"")
                .cacheControl(CacheControl.noStore())
                .body(base.getBody());
    }

    private String bearerToken(String authorization) {
        if (authorization == null || !authorization.regionMatches(true, 0, "Bearer ", 0, 7)) {
            return null;
        }
        String token = authorization.substring(7).trim();
        return token.isEmpty() ? null : token;
    }

    private void cleanup(long now) {
        authCodes.entrySet().removeIf(e -> e.getValue().expiresAt < now);
        accessTokens.entrySet().removeIf(e -> e.getValue().expiresAt < now);
    }

    private String randomToken(int bytes) {
        byte[] buf = new byte[bytes];
        random.nextBytes(buf);
        return b64(buf);
    }

    private static byte[] sha256(String text) {
        try {
            return MessageDigest.getInstance("SHA-256").digest(text.getBytes(StandardCharsets.UTF_8));
        } catch (Exception e) {
            throw new IllegalStateException("sha256 failed", e);
        }
    }

    private static String b64(byte[] bytes) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    private static boolean constantEquals(String a, String b) {
        if (a == null || b == null) {
            return false;
        }
        return MessageDigest.isEqual(a.getBytes(StandardCharsets.UTF_8), b.getBytes(StandardCharsets.UTF_8));
    }

    private static String trimToEmpty(String value) {
        return value == null ? "" : value.trim();
    }

    private static String stripTrailingSlash(String value) {
        if (value == null) {
            return "";
        }
        String out = value.trim();
        while (out.endsWith("/")) {
            out = out.substring(0, out.length() - 1);
        }
        return out;
    }

    private static String urlEncode(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8).replace("+", "%20");
    }

    private record ClientConfig(String clientId, String clientSecret, Set<String> redirectUris) {
    }

    private record AuthParams(String clientId, String redirectUri, String responseType, String scope,
                              String state, String nonce, String codeChallenge, String codeChallengeMethod) {
    }

    private static final class AuthCode {
        final long userId;
        final int pwdVersion;
        final String clientId;
        final String redirectUri;
        final String nonce;
        final String codeChallenge;
        final String scope;
        final long authTime;
        final long expiresAt;

        AuthCode(long userId, int pwdVersion, String clientId, String redirectUri, String nonce,
                 String codeChallenge, String scope, long authTime, long expiresAt) {
            this.userId = userId;
            this.pwdVersion = pwdVersion;
            this.clientId = clientId;
            this.redirectUri = redirectUri;
            this.nonce = nonce;
            this.codeChallenge = codeChallenge;
            this.scope = scope;
            this.authTime = authTime;
            this.expiresAt = expiresAt;
        }
    }

    private record AccessEntry(Map<String, Object> claims, long expiresAt) {
    }

    /** URL form decoding for HTTP Basic credentials (RFC 6749 §2.3.1). */
    private static final class URLDecoderHolder {
        static String decode(String value) {
            return java.net.URLDecoder.decode(value, StandardCharsets.UTF_8);
        }
    }
}
