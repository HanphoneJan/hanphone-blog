package com.example.blog.service.impl;

import com.example.blog.dao.UserRepository;
import com.example.blog.dao.UserMergeRepository;
import com.example.blog.enums.UserType;
import com.example.blog.po.User;
import com.example.blog.service.AuthSessionService;
import com.example.blog.service.UserService;
import com.example.blog.util.PasswordHasher;
import com.example.blog.util.MyBeanUtils;
import org.springframework.beans.BeanUtils;
import org.springframework.stereotype.Service;

import jakarta.transaction.Transactional;
import java.util.Date;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

@Service
public class UserServiceImpl implements UserService {

    private final UserRepository userRepository;
    private final UserMergeRepository userMergeRepository;
    private final AuthSessionService authSessionService;

    public UserServiceImpl(UserRepository userRepository,
                           UserMergeRepository userMergeRepository,
                           AuthSessionService authSessionService) {
        this.userRepository = Objects.requireNonNull(userRepository, "userRepository must not be null");
        this.userMergeRepository = Objects.requireNonNull(userMergeRepository, "userMergeRepository must not be null");
        this.authSessionService = Objects.requireNonNull(authSessionService, "authSessionService must not be null");
    }

    @Override
    public User checkUser(String username, String credential, boolean credentialIsPlaintext) {
        Objects.requireNonNull(username, "username must not be null");
        Objects.requireNonNull(credential, "credential must not be null");

        try {
            // 第一步：先通过用户名查询用户
            User user = userRepository.findByUsername(username);

            // 第二步：若用户名未查到，通过邮箱查询用户
            if (user == null) {
                user = userRepository.findByEmail(username); // 将入参username作为邮箱值查询
            }

            // 第三步：若用户名/邮箱均未查到，返回null
            if (user == null) {
                return null;
            }

            // 第四步：验证密码（无论通过用户名还是邮箱查到，均验证密码）
            if (!PasswordHasher.verify(credential, user.getPassword(), user.getPasswordLegacy(),
                    credentialIsPlaintext)) {
                return null;
            }

            // 第五步：老哈希 + 这次拿到了明文 → 就地升级成 Argon2id（I-02 迁移）
            if (PasswordHasher.shouldUpgrade(credential, user.getPassword(), credentialIsPlaintext)) {
                PasswordHasher.Stored upgraded = PasswordHasher.store(credential);
                user.setPassword(upgraded.password());
                user.setPasswordLegacy(upgraded.legacy());
                userRepository.save(user);
            }
            return user;
        } catch (Exception e) {
            throw new RuntimeException("Failed to check user", e);
        }
    }

    // 【新增】仅校验用户是否存在（用户名或邮箱已被占用）
    @Override
    public boolean isUserExists(String username, String email) {
        Objects.requireNonNull(username, "username must not be null");
        Objects.requireNonNull(email, "email must not be null");
        try {
            // 1. 检查用户名是否已存在
            User userByUsername = userRepository.findByUsername(username);
            if (userByUsername != null) {
                return true;
            }
            // 2. 检查邮箱是否已存在
            User userByEmail = userRepository.findByEmail(email);
            return userByEmail != null;
        } catch (Exception e) {
            throw new RuntimeException("Failed to check user existence", e);
        }
    }

    // 【新增】校验邮箱是否被其他用户占用
    @Override
    public boolean isEmailExists(String email, Long excludeUserId) {
        Objects.requireNonNull(email, "email must not be null");
        try {
            // 1. 检查邮箱是否已存在（排除当前用户）
            if (excludeUserId != null) {
                User userByEmail = userRepository.findByEmailAndExcludeId(email, excludeUserId);
                return userByEmail != null;
            } else {
                User userByEmail = userRepository.findByEmail(email);
                return userByEmail != null;
            }
        } catch (Exception e) {
            throw new RuntimeException("Failed to check email existence", e);
        }
    }

    @Transactional
    @Override
    public User findUserById(Long id) {
        Objects.requireNonNull(id, "id must not be null");

        try {
            return userRepository.getReferenceById(id);
        } catch (Exception e) {
            throw new RuntimeException("Failed to find user by id: " + id, e);
        }
    }

    @Override
    public User findUserByUsername(String username) {
        Objects.requireNonNull(username, "username must not be null");
        try {
            return userRepository.findByUsername(username);
        } catch (Exception e) {
            throw new RuntimeException("Failed to find user by username: " + username, e);
        }
    }

    @Override
    public User save(User user) {
        Objects.requireNonNull(user, "user must not be null");

        try {
            user.setCreateTime(new Date());
            user.setUpdateTime(new Date());
            if (user.getAvatar() == null || user.getAvatar().isEmpty()) {
                user.setAvatar("");
            }
            return userRepository.save(user);
        } catch (Exception e) {
            throw new RuntimeException("Failed to save user", e);
        }
    }

    @Transactional
    @Override
    public User updateUser(Long id, User admin) {
        Objects.requireNonNull(id, "id must not be null");
        Objects.requireNonNull(admin, "admin must not be null");

        try {
            User u = userRepository.getReferenceById(id);
            Objects.requireNonNull(u, "User not found with id: " + id);

            // passwordVersion / isOnline 不参与管理端更新：
            // - passwordVersion 被 @JsonIgnore（客户端拿不到，POST 回来时是默认 0），复制会把密码版本归零，
            //   让「改密码后旧 access token 立即失效」的保护失效；
            // - isOnline 是默认 false 的在线标记，编辑资料时被写成 false 会让在线用户显示成离线。
            BeanUtils.copyProperties(admin, u, MyBeanUtils.getNullPropertyNames(admin, "passwordVersion", "isOnline"));
            if (admin.getPassword() != null && !admin.getPassword().isEmpty()) {
                PasswordHasher.Stored stored = PasswordHasher.store(admin.getPassword());
                u.setPassword(stored.password());
                u.setPasswordLegacy(stored.legacy());
            }
            u.setUpdateTime(new Date()); // 确保更新时间被刷新
            return userRepository.save(u);
        } catch (Exception e) {
            throw new RuntimeException("Failed to update user with id: " + id, e);
        }
    }

    @Override
    public List<User> listUser() {
        try {
            return userRepository.findAll();
        } catch (Exception e) {
            throw new RuntimeException("Failed to list users", e);
        }
    }

    @Override
    public Boolean deleteUserById(Long id) {
        Objects.requireNonNull(id, "id must not be null");

        try {
            userRepository.deleteById(id);
            return true;
        } catch (Exception e) {
            throw new RuntimeException("Failed to delete user with id: " + id, e);
        }
    }

    @Override
    @Transactional
    public Boolean resetPassword(String newPassword, String email) {
        Objects.requireNonNull(newPassword, "newPassword must not be null");
        Objects.requireNonNull(email, "email must not be null");

        try {
            User user = userRepository.findByEmail(email);
            Objects.requireNonNull(user, "User not found with email: " + email);

            PasswordHasher.Stored stored = PasswordHasher.store(newPassword);
            int affectedRows = userRepository.resetPassword(user.getId(), stored.password(), stored.legacy());
            if (affectedRows > 0) {
                // 改密码 = 全端下线（旧 access 因 pwdv 变化立即失效）
                authSessionService.onPasswordChanged(user.getId(), null);
            }
            return affectedRows > 0;
        } catch (Exception e) {
            throw new RuntimeException("Failed to reset password for email: " + email, e);
        }
    }

    @Override
    @Transactional
    public Boolean resetPasswordAdmin(Long userId, String newPassword) {
        Objects.requireNonNull(userId, "userId must not be null");
        Objects.requireNonNull(newPassword, "newPassword must not be null");

        try {
            PasswordHasher.Stored stored = PasswordHasher.store(newPassword);
            int affectedRows = userRepository.resetPassword(userId, stored.password(), stored.legacy());
            if (affectedRows > 0) {
                authSessionService.onPasswordChanged(userId, null);
            }
            return affectedRows > 0;
        } catch (Exception e) {
            throw new RuntimeException("Failed to reset password for user id: " + userId, e);
        }
    }

    @Override
    public User getCurrentUser(Long userId) {
        Objects.requireNonNull(userId, "userId must not be null");

        try {
            User user = userRepository.getReferenceById(userId);
            return clearSensitiveFields(user);
        } catch (Exception e) {
            throw new RuntimeException("Failed to get current user with id: " + userId, e);
        }
    }

    @Override
    @Transactional
    public User updateCurrentUser(Long userId, User user, boolean emailChanged, String keepSid) {
        Objects.requireNonNull(userId, "userId must not be null");
        Objects.requireNonNull(user, "user must not be null");

        try {
            User existingUser = userRepository.getReferenceById(userId);
            Objects.requireNonNull(existingUser, "User not found with id: " + userId);

            // 如果邮箱被修改，需要检查新邮箱是否被其他用户占用
            if (emailChanged && user.getEmail() != null) {
                // 检查新邮箱是否被其他用户占用
                if (isEmailExists(user.getEmail().trim(), userId)) {
                    throw new RuntimeException("该邮箱已被绑定");
                }
            }

            // 只更新允许修改的字段
            if (user.getNickname() != null) {
                existingUser.setNickname(user.getNickname());
            }
            if (user.getEmail() != null) {
                existingUser.setEmail(user.getEmail().trim());
            }
            boolean passwordChanged = false;
            if (user.getPassword() != null && !user.getPassword().isEmpty()) {
                PasswordHasher.Stored stored = PasswordHasher.store(user.getPassword());
                existingUser.setPassword(stored.password());
                existingUser.setPasswordLegacy(stored.legacy());
                passwordChanged = true;
            }
            if (user.getAvatar() != null) {
                existingUser.setAvatar(user.getAvatar());
            }

            existingUser.setUpdateTime(new Date());
            User saved = userRepository.save(existingUser);
            if (passwordChanged) {
                // 注意：这里会吊销「当前正在用的这个会话」，客户端需要用新密码重新登录
                authSessionService.onPasswordChanged(userId, keepSid);
            }
            return saved;
        } catch (RuntimeException e) {
            throw e;
        } catch (Exception e) {
            throw new RuntimeException("Failed to update current user with id: " + userId, e);
        }
    }

    @Override
    public User clearSensitiveFields(User user) {
        if (user == null) {
            return null;
        }
        user.setPassword(null);
        user.setPasswordLegacy(null);
        user.setLoginLat(null);
        user.setLoginLng(null);
        return user;
    }

    @Override
    public List<User> getOnlineUsers() {
        try {
            return userRepository.findByIsOnlineTrue();
        } catch (Exception e) {
            throw new RuntimeException("Failed to get online users", e);
        }
    }

    @Override
    @Transactional
    public Boolean setUserOnlineStatus(Long userId, Boolean isOnline) {
        Objects.requireNonNull(userId, "userId must not be null");
        Objects.requireNonNull(isOnline, "isOnline must not be null");

        try {
            int affectedRows = userRepository.updateOnlineStatus(userId, isOnline, new Date());
            return affectedRows > 0;
        } catch (Exception e) {
            throw new RuntimeException("Failed to set online status for user: " + userId, e);
        }
    }

    @Override
    @Transactional
    public Map<String, Object> bindOauth(Long currentUserId, String provider, String providerId) {
        Objects.requireNonNull(currentUserId, "currentUserId must not be null");
        Objects.requireNonNull(provider, "provider must not be null");
        Objects.requireNonNull(providerId, "providerId must not be null");

        User currentUser = userRepository.findById(currentUserId)
                .orElseThrow(() -> new RuntimeException("Current user not found"));

        // 如果当前用户已经绑定了该平台的不同账号，不允许覆盖
        String existingId = getProviderId(currentUser, provider);
        if (existingId != null && !existingId.equals(providerId)) {
            throw new RuntimeException("当前账号已绑定其他" + provider + "账号，请先解绑");
        }

        // 如果已经绑定了相同的 ID，无需操作
        if (existingId != null && existingId.equals(providerId)) {
            return null;
        }

        // 检查 providerId 是否已被占用
        User existingOauthUser = findUserByProviderId(provider, providerId);
        if (existingOauthUser == null) {
            // 正常绑定
            setProviderId(currentUser, provider, providerId);
            currentUser.setOauthProvider(provider);
            currentUser.setUpdateTime(new Date());
            userRepository.save(currentUser);
            return null;
        }

        // 如果绑定在当前用户自己身上，直接返回
        if (existingOauthUser.getId().equals(currentUserId)) {
            return null;
        }

        // 账号合并：以 currentUser 为主，合并 existingOauthUser
        Long sourceId = existingOauthUser.getId();
        Long targetId = currentUser.getId();

        userMergeRepository.mergeBlogs(sourceId, targetId);
        userMergeRepository.mergeEssays(sourceId, targetId);
        userMergeRepository.mergeComments(sourceId, targetId);
        userMergeRepository.mergeEssayComments(sourceId, targetId);
        userMergeRepository.mergeBlogLikes(sourceId, targetId);
        userMergeRepository.mergeEssayLikes(sourceId, targetId);
        userMergeRepository.mergePrivateMessagesSent(sourceId, targetId);
        userMergeRepository.mergePrivateMessagesReceived(sourceId, targetId);

        Map<String, Object> result = new HashMap<>();
        result.put("mergedFromNickname", existingOauthUser.getNickname());
        result.put("wasAdmin", UserType.ADMIN.getCode().equals(existingOauthUser.getType()));

        userRepository.delete(existingOauthUser);

        setProviderId(currentUser, provider, providerId);
        currentUser.setOauthProvider(provider);
        currentUser.setUpdateTime(new Date());
        userRepository.save(currentUser);

        return result;
    }

    @Override
    @Transactional
    public void unbindOauth(Long userId, String provider) {
        Objects.requireNonNull(userId, "userId must not be null");
        Objects.requireNonNull(provider, "provider must not be null");

        User user = userRepository.findById(userId)
                .orElseThrow(() -> new RuntimeException("User not found"));

        // 检查解绑后必须能登录
        if ((user.getPassword() == null || user.getPassword().isEmpty())
                && (user.getEmail() == null || user.getEmail().isEmpty())) {
            throw new RuntimeException("请先设置密码或邮箱，再解除绑定");
        }

        setProviderId(user, provider, null);
        user.setUpdateTime(new Date());
        userRepository.save(user);
    }

    private User findUserByProviderId(String provider, String providerId) {
        if ("github".equals(provider)) return userRepository.findByGithubId(providerId);
        if ("google".equals(provider)) return userRepository.findByGoogleId(providerId);
        throw new RuntimeException("Unknown provider: " + provider);
    }

    private String getProviderId(User user, String provider) {
        if ("github".equals(provider)) return user.getGithubId();
        if ("google".equals(provider)) return user.getGoogleId();
        throw new RuntimeException("Unknown provider: " + provider);
    }

    private void setProviderId(User user, String provider, String id) {
        if ("github".equals(provider)) user.setGithubId(id);
        else if ("google".equals(provider)) user.setGoogleId(id);
        else throw new RuntimeException("Unknown provider: " + provider);
    }
}