package com.example.blog.util;

import org.bouncycastle.crypto.generators.Argon2BytesGenerator;
import org.bouncycastle.crypto.params.Argon2Parameters;
import org.mindrot.jbcrypt.BCrypt;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;

/**
 * 口令哈希：新口令用 Argon2id，老口令（客户端预哈希时代）仍用 bcrypt 校验并透明升级。
 *
 * 为什么改（2026-12 安全评估 I-02）：此前客户端先做 `md5(明文)` 再传，服务端 bcrypt 它。
 * 副作用有两个，都是实打实的问题：
 * 1. 注册/重置的复杂度校验跑在 md5 上（32 位十六进制必然含字母和数字），策略形同虚设；
 * 2. 库泄露后破解 bcrypt 得到的就是「服务端接受的凭据」，不需要还原明文即可登录。
 *
 * 迁移策略（双轨）：
 * - 新客户端直接把明文放进 `password`，另外带一个 `passwordMd5` 说明「这是明文」；
 * - 服务端能拿到明文时用 Argon2id 存，同时用 `password_legacy` 保留 bcrypt(md5)，
 *   让还没升级的老客户端继续能登录；
 * - 老客户端仍只发 md5，按老规则校验，不做任何破坏；
 * - 一两个版本后删掉 legacy 列与 md5 分支。
 *
 * 存量数据格式：`$argon2id$...` = 新方案；`$2a$...` = 老方案（bcrypt of md5）。
 */
public final class PasswordHasher {

    /** Argon2id 参数（OWASP 推荐档：19 MiB、2 轮、单线程） */
    private static final int ARGON2_MEMORY_KB = 19_456;
    private static final int ARGON2_ITERATIONS = 2;
    private static final int ARGON2_PARALLELISM = 1;
    private static final int ARGON2_VERSION = 19;
    private static final int SALT_BYTES = 16;
    private static final int HASH_BYTES = 32;

    private static final SecureRandom RANDOM = new SecureRandom();

    /** 一次「存库」需要写的两列：主哈希 + 给老客户端用的兼容哈希（可为 null） */
    public record Stored(String password, String legacy) {
    }

    private PasswordHasher() {
    }

    /** 32 位十六进制（可带大写）—— 老客户端预哈希的形态 */
    public static boolean looksLikeMd5(String value) {
        return value != null && value.matches("^[0-9a-fA-F]{32}$");
    }

    public static boolean isArgon2(String stored) {
        return stored != null && stored.startsWith("$argon2id$");
    }

    /**
     * 按凭据形态决定怎么存：
     * - 看起来像 md5 → 只能沿用老方案（bcrypt(md5)），没有明文可用来算 Argon2id；
     * - 是明文 → Argon2id 主哈希 + bcrypt(md5) 兼容哈希。
     */
    public static Stored store(String credential) {
        if (credential == null || credential.isEmpty()) {
            throw new IllegalArgumentException("password must not be empty");
        }
        if (looksLikeMd5(credential)) {
            return new Stored(BCrypt.hashpw(credential, BCrypt.gensalt(12)), null);
        }
        String legacy = BCrypt.hashpw(md5Hex(credential), BCrypt.gensalt(12));
        return new Stored(argon2id(credential), legacy);
    }

    /**
     * 校验凭据。
     *
     * @param credential 客户端送来的值：新客户端是明文，老客户端是 md5
     * @param plainHint  是否明确知道这是明文（客户端带了 `passwordMd5` 字段时为 true，
     *                   用于排除「明文恰好是 32 位十六进制」的误判）
     */
    public static boolean verify(String credential, String storedPassword, String storedLegacy, boolean plainHint) {
        if (credential == null || credential.isEmpty() || storedPassword == null) {
            return false;
        }
        boolean md5Form = !plainHint && looksLikeMd5(credential);

        if (isArgon2(storedPassword)) {
            if (!md5Form && argon2idVerify(credential, storedPassword)) {
                return true;
            }
            // 老客户端：拿 md5 与兼容哈希比对
            String md5 = md5Form ? credential.toLowerCase() : md5Hex(credential);
            return storedLegacy != null && bcryptVerify(md5, storedLegacy);
        }

        // 老存储（bcrypt of md5）
        String md5 = md5Form ? credential : md5Hex(credential);
        return bcryptVerify(md5, storedPassword);
    }

    /** 登录成功后判断是否需要顺手升级到 Argon2id（需要拿到明文才有意义） */
    public static boolean shouldUpgrade(String credential, String storedPassword, boolean plainHint) {
        if (credential == null || isArgon2(storedPassword)) {
            return false;
        }
        return plainHint || !looksLikeMd5(credential);
    }

    // ------------------------------------------------------------------

    public static String argon2id(String password) {
        byte[] salt = new byte[SALT_BYTES];
        RANDOM.nextBytes(salt);
        byte[] hash = argon2idRaw(password, salt, ARGON2_MEMORY_KB, ARGON2_ITERATIONS,
                ARGON2_PARALLELISM, HASH_BYTES);
        return "$argon2id$v=" + ARGON2_VERSION
                + "$m=" + ARGON2_MEMORY_KB + ",t=" + ARGON2_ITERATIONS + ",p=" + ARGON2_PARALLELISM
                + "$" + Base64.getEncoder().withoutPadding().encodeToString(salt)
                + "$" + Base64.getEncoder().withoutPadding().encodeToString(hash);
    }

    static boolean argon2idVerify(String password, String encoded) {
        try {
            String[] parts = encoded.split("\\$");
            // ['', 'argon2id', 'v=19', 'm=...,t=...,p=...', salt, hash]
            if (parts.length != 6) {
                return false;
            }
            int version = Integer.parseInt(parts[2].substring(2));
            int memory = 0;
            int iterations = 0;
            int parallelism = 0;
            for (String pair : parts[3].split(",")) {
                String[] kv = pair.split("=");
                if (kv.length != 2) {
                    return false;
                }
                switch (kv[0]) {
                    case "m" -> memory = Integer.parseInt(kv[1]);
                    case "t" -> iterations = Integer.parseInt(kv[1]);
                    case "p" -> parallelism = Integer.parseInt(kv[1]);
                    default -> {
                        return false;
                    }
                }
            }
            if (version != ARGON2_VERSION || memory < 8 || iterations < 1 || parallelism < 1) {
                return false;
            }
            byte[] salt = Base64.getDecoder().decode(parts[4]);
            byte[] expected = Base64.getDecoder().decode(parts[5]);
            byte[] actual = argon2idRaw(password, salt, memory, iterations, parallelism, expected.length);
            return MessageDigest.isEqual(expected, actual);
        } catch (RuntimeException e) {
            return false;
        }
    }

    private static byte[] argon2idRaw(String password, byte[] salt, int memoryKb, int iterations,
                                      int parallelism, int hashBytes) {
        Argon2Parameters params = new Argon2Parameters.Builder(Argon2Parameters.ARGON2_id)
                .withVersion(ARGON2_VERSION)
                .withSalt(salt)
                .withMemoryAsKB(memoryKb)
                .withIterations(iterations)
                .withParallelism(parallelism)
                .build();
        Argon2BytesGenerator generator = new Argon2BytesGenerator();
        generator.init(params);
        byte[] out = new byte[hashBytes];
        generator.generateBytes(password.toCharArray(), out);
        return out;
    }

    private static boolean bcryptVerify(String value, String hashed) {
        try {
            return BCrypt.checkpw(value, hashed);
        } catch (RuntimeException e) {
            return false;
        }
    }

    public static String md5Hex(String value) {
        try {
            MessageDigest digest = MessageDigest.getInstance("MD5");
            byte[] hash = digest.digest(value.getBytes(StandardCharsets.UTF_8));
            StringBuilder sb = new StringBuilder(hash.length * 2);
            for (byte b : hash) {
                sb.append(Character.forDigit((b >> 4) & 0xF, 16));
                sb.append(Character.forDigit(b & 0xF, 16));
            }
            return sb.toString();
        } catch (Exception e) {
            throw new IllegalStateException("MD5 不可用", e);
        }
    }
}
