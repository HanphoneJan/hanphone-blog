package com.example.blog.web;

import com.example.blog.enums.UserType;
import com.example.blog.po.Result;
import com.example.blog.po.StatusCode;
import com.example.blog.po.User;
import com.example.blog.service.AuthSessionService;
import com.example.blog.service.EmailCaptchaService;
import com.example.blog.service.LoginThrottleService;
import com.example.blog.service.UserService;
import com.example.blog.util.PasswordHasher;
import com.example.blog.util.ClientIpUtil;
import com.example.blog.util.DeviceNameUtil;
import com.example.blog.util.TokenUtil;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.*;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import java.util.Date;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@RestController
public class UserController {

    private static final Logger log = LoggerFactory.getLogger(UserController.class);

    private final UserService userService;
    private final EmailCaptchaService emailCaptchaService;
    private final AuthSessionService authSessionService;
    private final LoginThrottleService loginThrottleService;

    @Value("${password.min-length:8}")
    private int minPasswordLength;

    // 密码至少包含字母和数字，最小长度由配置决定
    private static final Pattern PASSWORD_PATTERN = Pattern.compile("^(?=.*[a-zA-Z])(?=.*\\d).+$");

    public UserController(UserService userService,
                          EmailCaptchaService emailCaptchaService,
                          AuthSessionService authSessionService,
                          LoginThrottleService loginThrottleService) {
        this.userService = userService;
        this.authSessionService = authSessionService;
        this.emailCaptchaService = emailCaptchaService;
        this.loginThrottleService = loginThrottleService;
    }

    @PostMapping(value = "/login")
    public Result<Map<String, Object>> login(@RequestBody User u, HttpServletRequest request) {
        if (u == null || u.getUsername() == null || u.getPassword() == null) {
            return new Result<>(false, StatusCode.ERROR, "用户名和密码不能为空", null);
        }
        // 用户名维度节流：IP 限流由 PublicWriteRateLimitFilter 兜底，这里防“换 IP 撞同一个账号”
        if (loginThrottleService.isBlocked(u.getUsername())) {
            log.warn("登录失败次数过多，已锁定 username={} ip={}", u.getUsername(), ClientIpUtil.getClientIp(request));
            return new Result<>(false, StatusCode.ERROR, "尝试过于频繁，请 15 分钟后再试", null);
        }
        // 新客户端会把明文放进 password，并附带 passwordMd5 说明这一点（老客户端只发明文 md5）
        boolean credentialIsPlaintext = u.getPasswordMd5() != null;
        User user = userService.checkUser(u.getUsername(), u.getPassword(), credentialIsPlaintext);
        if (user != null) {
            loginThrottleService.reset(u.getUsername());
            // 长期登录：access（短）+ refresh（长，可吊销）
            AuthSessionService.TokenBundle bundle = authSessionService.create(
                    user,
                    DeviceNameUtil.resolve(request),
                    request.getHeader("User-Agent"),
                    ClientIpUtil.getClientIp(request)
            );
            Map<String, Object> info = new HashMap<>();
            user.setLoginProvince(u.getLoginProvince());
            user.setLoginCity(u.getLoginCity());
            user.setLoginLat(u.getLoginLat());
            user.setLoginLng(u.getLoginLng());
            user.setLastLoginTime(new Date());
            User newUser = userService.save(user);
            userService.clearSensitiveFields(newUser);
            info.put("user", newUser);
            info.put("token", bundle.getAccessToken());
            info.put("expire", bundle.getAccessExpire());
            info.put("refreshToken", bundle.getRefreshToken());
            info.put("refreshExpire", bundle.getRefreshExpire());
            info.put("sid", bundle.getSid());

            return new Result<>(true, StatusCode.OK, "登录成功", info);
        } else {
            loginThrottleService.recordFailure(u.getUsername());
            return new Result<>(true, StatusCode.ERROR, "登录失败", null);
        }
    }

    @PostMapping(value = "/register")
    public Result<Map<String, Object>> post(@RequestBody Map<String, Object> para, HttpServletRequest request) {
        try {
            if (para == null) {
                return new Result<>(false, StatusCode.ERROR, "用户名、密码和邮箱不能为空", null);
            }
            String username = para.get("username") != null ? para.get("username").toString().trim() : null;
            String email = para.get("email") != null ? para.get("email").toString().trim() : null;
            String password = para.get("password") != null ? para.get("password").toString() : null;
            String nickname = para.get("nickname") != null ? para.get("nickname").toString() : "";
            String avatar = para.get("avatar") != null ? para.get("avatar").toString() : "";
            String captcha = para.get("captcha") != null ? para.get("captcha").toString().trim() : null;

            if (username == null || password == null || email == null) {
                return new Result<>(false, StatusCode.ERROR, "用户名、密码和邮箱不能为空", null);
            }

            // 密码复杂度校验：只对明文生效。
            // 老客户端发的是 32 位十六进制 md5，对它做「长度/字母数字」校验毫无意义
            // （永远通过），所以那种形态直接跳过（2026-12 评估 I-02）。
            boolean plainPassword = para.get("passwordMd5") != null || !PasswordHasher.looksLikeMd5(password);
            if (plainPassword) {
                if (password.length() < minPasswordLength) {
                    return new Result<>(false, StatusCode.ERROR, "密码长度不能少于" + minPasswordLength + "位", null);
                }
                if (!PASSWORD_PATTERN.matcher(password).matches()) {
                    return new Result<>(false, StatusCode.ERROR, "密码必须包含字母和数字", null);
                }
            }

            // 邮箱验证码校验（注册专用场景，防跨场景复用）
            if (captcha == null || captcha.isEmpty()) {
                return new Result<>(false, StatusCode.ERROR, "请输入验证码", null);
            }
            if (!emailCaptchaService.validateCaptcha(email, EmailCaptchaService.SCENE_REGISTER, captcha)) {
                return new Result<>(false, StatusCode.ERROR, "验证码错误或已过期", null);
            }

            // 分别检查用户名和邮箱是否已被占用
            User existingUserByUsername = userService.findUserByUsername(username);
            if (existingUserByUsername != null) {
                return new Result<>(false, StatusCode.ERROR, "用户名已被占用", null);
            }
            if (userService.isEmailExists(email, null)) {
                return new Result<>(false, StatusCode.ERROR, "邮箱已被绑定", null);
            }

            User u = new User();
            u.setUsername(username);
            u.setEmail(email);
            u.setNickname(nickname);
            u.setAvatar(avatar);
            PasswordHasher.Stored stored = PasswordHasher.store(password);
            u.setPassword(stored.password());
            u.setPasswordLegacy(stored.legacy());
            u.setType(UserType.NORMAL.getCode());
            User user = userService.save(u);
            userService.clearSensitiveFields(user);
            AuthSessionService.TokenBundle bundle = authSessionService.create(
                    user,
                    DeviceNameUtil.resolve(request),
                    request.getHeader("User-Agent"),
                    ClientIpUtil.getClientIp(request)
            );
            Map<String, Object> info = new HashMap<>();
            info.put("user", user);
            info.put("token", bundle.getAccessToken());
            info.put("expire", bundle.getAccessExpire());
            info.put("refreshToken", bundle.getRefreshToken());
            info.put("refreshExpire", bundle.getRefreshExpire());
            info.put("sid", bundle.getSid());
            return new Result<>(true, StatusCode.OK, "注册并登录成功", info);
        } catch (Exception e) {
            log.error("注册失败", e);
            return new Result<>(false, StatusCode.ERROR, "注册失败", null);
        }
    }

    // 重置密码接口：无具体数据返回（null），泛型指定为Void
    @PostMapping(value="/user/resetPassword")
    public Result<Void> resetPassword(@RequestBody Map<String,String> para) {
        try{
            String newPassword = para.get("newPassword");
            String captcha = para.get("captcha");
            String email = para.get("email");
            boolean plainPassword = para.get("passwordMd5") != null
                    || !PasswordHasher.looksLikeMd5(newPassword == null ? "" : newPassword);
            if (newPassword == null || newPassword.length() < minPasswordLength) {
                return new Result<>(false, StatusCode.ERROR, "密码长度不能少于" + minPasswordLength + "位", null);
            }
            if (plainPassword && !PASSWORD_PATTERN.matcher(newPassword).matches()) {
                return new Result<>(false, StatusCode.ERROR, "密码必须包含字母和数字", null);
            }
            if(emailCaptchaService.validateCaptcha(email,captcha)){
                if(userService.resetPassword(newPassword,email)){
                    return new Result<>(true, StatusCode.OK, "重置密码成功", null);
                }
                return new Result<>(true, StatusCode.ERROR, "重置密码失败", null);
            }
            return new Result<>(true, StatusCode.ERROR, "重置密码失败", null);
        }catch (Exception e){
            return new Result<>(true, StatusCode.ERROR, "重置密码失败", null);
        }
    }

    // 发送验证码接口：无具体数据返回（null），泛型指定为Void
    @PostMapping(value="/user/sendCaptcha")
    public Result<Void> sendCaptcha(@RequestBody Map<String,String> para) {
        try{
            String email = para.get("email");
            if (email == null || email.trim().isEmpty()) {
                return new Result<>(false, StatusCode.ERROR, "邮箱地址不能为空", null);
            }
            String scene = para.getOrDefault("scene", EmailCaptchaService.SCENE_GENERAL);
            // scene 白名单：仅允许 general / register，防止构造任意 Redis key
            if (!EmailCaptchaService.SCENE_GENERAL.equals(scene) && !EmailCaptchaService.SCENE_REGISTER.equals(scene)) {
                scene = EmailCaptchaService.SCENE_GENERAL;
            }
            if(emailCaptchaService.sendCaptcha(email.trim(), scene)){
                return new Result<>(true, StatusCode.OK, "发送验证码成功", null);
            }
            return new Result<>(true, StatusCode.ERROR, "发送验证码失败", null);
        }catch (Exception e){
            return new Result<>(true, StatusCode.ERROR, "发送验证码失败", null);
        }
    }

    @GetMapping("/logout")
    public Result<Void>  logout(HttpSession session){
        session.removeAttribute("user");
        return new Result<>(true, StatusCode.OK, "退出登录成功", null);
    }

    // 获取当前用户信息
    @PostMapping("/user/current")
    public Result<User> getCurrentUser(@RequestBody Map<String, Long> para, HttpServletRequest request) {
        try {
            String token = request.getHeader("token");
            Long userId = para.get("userId");
            
            if (userId == null) {
                return new Result<>(false, StatusCode.ERROR, "用户ID不能为空", null);
            }

            // 验证 token 和权限
            if (token == null || token.trim().isEmpty()) {
                return new Result<>(false, StatusCode.ERROR, "token不能为空", null);
            }

            if (!TokenUtil.verifyAccess(token, userId)) {
                return new Result<>(false, StatusCode.ERROR, "无权限访问", null);
            }

            User user = userService.getCurrentUser(userId);
            return new Result<>(true, StatusCode.OK, "获取用户信息成功", user);
        } catch (Exception e) {
            return new Result<>(false, StatusCode.ERROR, "获取用户信息失败", null);
        }
    }

    // 更新当前用户信息
    @PostMapping("/user/current/update")
    public Result<User> updateCurrentUser(@RequestBody Map<String, Object> para, HttpServletRequest request) {
        try {
            String token = request.getHeader("token");
            Long userId = Long.valueOf(para.get("userId").toString());
            
            // 使用 ObjectMapper 将 LinkedHashMap 转换为 User 对象
            ObjectMapper mapper = new ObjectMapper();
            User user = mapper.convertValue(para.get("user"), User.class);

            if (userId == null || user == null) {
                return new Result<>(false, StatusCode.ERROR, "用户ID或用户信息不能为空", null);
            }

            // 验证 token 和权限
            if (token == null || token.trim().isEmpty()) {
                return new Result<>(false, StatusCode.ERROR, "token不能为空", null);
            }

            if (!TokenUtil.verifyAccess(token, userId)) {
                return new Result<>(false, StatusCode.ERROR, "无权限访问", null);
            }

            // 获取当前用户信息，判断邮箱是否被修改
            User currentUser = userService.getCurrentUser(userId);

            // 判断邮箱是否被修改
            boolean emailChanged = false;
            if (user.getEmail() != null && !user.getEmail().trim().isEmpty()) {
                emailChanged = !user.getEmail().trim().equals(currentUser.getEmail());
            }

            // 如果邮箱被修改，且当前用户不是管理员，需要验证验证码
            if (emailChanged && !UserType.ADMIN.getCode().equals(currentUser.getType())) {
                String captcha = para.get("captcha") != null ? para.get("captcha").toString() : null;
                if (captcha == null || captcha.trim().isEmpty()) {
                    return new Result<>(false, StatusCode.ERROR, "修改邮箱需要验证码", null);
                }

                // 验证验证码（验证码是针对新邮箱的）
                if (!emailCaptchaService.validateCaptcha(user.getEmail().trim(), captcha.trim())) {
                    return new Result<>(false, StatusCode.ERROR, "验证码错误或已过期", null);
                }
            }

            User updatedUser = userService.updateCurrentUser(userId, user, emailChanged, TokenUtil.getSid(token));
            userService.clearSensitiveFields(updatedUser);
            return new Result<>(true, StatusCode.OK, "更新用户信息成功", updatedUser);
        } catch (RuntimeException e) {
            return new Result<>(false, StatusCode.ERROR, e.getMessage(), null);
        } catch (Exception e) {
            return new Result<>(false, StatusCode.ERROR, "更新用户信息失败", null);
        }
    }

    // 绑定 OAuth 账号（需登录）
    @PostMapping("/user/bind/oauth")
    public Result<Map<String, Object>> bindOauth(@RequestBody Map<String, String> para,
                                                  HttpServletRequest request) {
        try {
            String token = request.getHeader("token");
            Long userId = Long.valueOf(para.get("userId"));
            String provider = para.get("provider");
            String providerId = para.get("providerId");

            if (userId == null || provider == null || providerId == null) {
                return new Result<>(false, StatusCode.ERROR, "参数不完整", null);
            }

            if (token == null || token.trim().isEmpty()) {
                return new Result<>(false, StatusCode.ERROR, "token不能为空", null);
            }

            if (!TokenUtil.verifyAccess(token, userId)) {
                return new Result<>(false, StatusCode.ERROR, "无权限访问", null);
            }

            Map<String, Object> mergeResult = userService.bindOauth(userId, provider, providerId);

            if (mergeResult != null) {
                Map<String, Object> info = new HashMap<>();
                info.put("merged", true);
                info.put("mergedFromNickname", mergeResult.get("mergedFromNickname"));
                info.put("wasAdmin", mergeResult.get("wasAdmin"));
                return new Result<>(true, StatusCode.OK, provider + " 账号绑定成功，已合并历史账号数据", info);
            }

            return new Result<>(true, StatusCode.OK, provider + " 账号绑定成功", null);
        } catch (RuntimeException e) {
            return new Result<>(false, StatusCode.ERROR, e.getMessage(), null);
        } catch (Exception e) {
            return new Result<>(false, StatusCode.ERROR, "绑定失败", null);
        }
    }

    // 解绑 OAuth 账号（需登录）
    @PostMapping("/user/unbind/oauth")
    public Result<Void> unbindOauth(@RequestBody Map<String, String> para,
                                     HttpServletRequest request) {
        try {
            String token = request.getHeader("token");
            String userIdStr = para.get("userId");
            String provider = para.get("provider");

            if (userIdStr == null || provider == null) {
                return new Result<>(false, StatusCode.ERROR, "参数不完整", null);
            }

            Long userId = Long.valueOf(userIdStr);

            if (token == null || token.trim().isEmpty()) {
                return new Result<>(false, StatusCode.ERROR, "token不能为空", null);
            }

            if (!TokenUtil.verifyAccess(token, userId)) {
                return new Result<>(false, StatusCode.ERROR, "无权限访问", null);
            }

            userService.unbindOauth(userId, provider);
            return new Result<>(true, StatusCode.OK, "解除" + provider + "绑定成功", null);
        } catch (RuntimeException e) {
            return new Result<>(false, StatusCode.ERROR, e.getMessage(), null);
        } catch (Exception e) {
            return new Result<>(false, StatusCode.ERROR, "解绑失败", null);
        }
    }
}