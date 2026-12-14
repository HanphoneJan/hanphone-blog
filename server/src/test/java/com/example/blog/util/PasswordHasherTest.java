package com.example.blog.util;

import org.junit.jupiter.api.Test;
import org.mindrot.jbcrypt.BCrypt;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 口令哈希迁移（2026-12 评估 I-02）。
 *
 * 盯住三件事：
 * 1. 新口令走 Argon2id，老口令（bcrypt of md5）仍能校验；
 * 2. 老客户端只发 md5 时不被当成明文、不会被误升级；
 * 3. 明文登录时能识别「该升级」，并把兼容哈希一起写好。
 */
class PasswordHasherTest {

    @Test
    void argon2idFormatAndVerify() {
        String encoded = PasswordHasher.argon2id("s3cret-Pass");
        assertTrue(encoded.startsWith("$argon2id$v=19$m=19456,t=2,p=1$"), encoded);
        assertTrue(PasswordHasher.argon2idVerify("s3cret-Pass", encoded));
        assertFalse(PasswordHasher.argon2idVerify("s3cret-pass", encoded));
        // 同一口令两次哈希盐不同
        assertFalse(encoded.equals(PasswordHasher.argon2id("s3cret-Pass")));
    }

    @Test
    void md5Detection() {
        assertTrue(PasswordHasher.looksLikeMd5("e10adc3949ba59abbe56e057f20f883e"));
        assertTrue(PasswordHasher.looksLikeMd5("E10ADC3949BA59ABBE56E057F20F883E"));
        assertFalse(PasswordHasher.looksLikeMd5("123456"));
        assertFalse(PasswordHasher.looksLikeMd5(null));
        assertEquals("e10adc3949ba59abbe56e057f20f883e", PasswordHasher.md5Hex("123456"));
    }

    @Test
    void plaintextIsStoredAsArgon2WithLegacyHash() {
        PasswordHasher.Stored stored = PasswordHasher.store("CorrectHorse9");
        assertTrue(PasswordHasher.isArgon2(stored.password()));
        assertNotNull(stored.legacy(), "迁移期必须同时写兼容哈希，否则老客户端登不上");
        // 老客户端发 md5 也能过
        assertTrue(PasswordHasher.verify(
                PasswordHasher.md5Hex("CorrectHorse9"), stored.password(), stored.legacy(), false));
        // 新客户端发明文同样能过
        assertTrue(PasswordHasher.verify("CorrectHorse9", stored.password(), stored.legacy(), true));
        assertFalse(PasswordHasher.verify("wrong", stored.password(), stored.legacy(), true));
    }

    @Test
    void legacyStoredPasswordStillVerifiesBothForms() {
        String legacyStored = BCrypt.hashpw(PasswordHasher.md5Hex("old-pass1"), BCrypt.gensalt(10));
        assertFalse(PasswordHasher.isArgon2(legacyStored));
        assertTrue(PasswordHasher.verify(PasswordHasher.md5Hex("old-pass1"), legacyStored, null, false));
        assertTrue(PasswordHasher.verify("old-pass1", legacyStored, null, true));
        // 没带 passwordMd5 标记的明文也能过：服务端把它 md5 后再比（老客户端之外的新壳也走这条路）
        assertTrue(PasswordHasher.verify("old-pass1", legacyStored, null, false));
    }

    @Test
    void md5CredentialIsNotTreatedAsPlaintextOrUpgraded() {
        PasswordHasher.Stored stored = PasswordHasher.store(PasswordHasher.md5Hex("whatever1"));
        assertFalse(PasswordHasher.isArgon2(stored.password()), "只有 md5 时没有明文可用，不能算 Argon2id");
        assertNull(stored.legacy());
        assertFalse(PasswordHasher.shouldUpgrade(
                PasswordHasher.md5Hex("whatever1"), stored.password(), false));
        assertTrue(PasswordHasher.shouldUpgrade("whatever1", stored.password(), true));
    }

    @Test
    void malformedStoredValueFailsClosed() {
        assertFalse(PasswordHasher.verify("x", "$argon2id$v=19$m=19456,t=2,p=1$bad$bad", null, true));
        assertFalse(PasswordHasher.verify("x", "not-a-hash", null, true));
        assertFalse(PasswordHasher.verify(null, "$2a$10$abc", null, true));
    }
}
