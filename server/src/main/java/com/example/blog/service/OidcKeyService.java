package com.example.blog.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.Signature;
import java.security.interfaces.RSAPrivateCrtKey;
import java.security.interfaces.RSAPrivateKey;
import java.security.interfaces.RSAPublicKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.RSAPublicKeySpec;
import java.util.Arrays;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * RSA key + minimal RS256 JWT/JWKS support for the built-in OIDC provider.
 *
 * <p>The private key is loaded from {@code OIDC_RSA_PRIVATE_KEY_B64} (base64 PKCS#8 DER).
 * If the variable is absent (local development/tests) an ephemeral 2048-bit key is generated;
 * production should configure a persistent key so ID tokens stay verifiable across restarts.
 */
@Component
public class OidcKeyService {

    private final String kid;
    private final RSAPrivateKey privateKey;
    private final RSAPublicKey publicKey;
    private final ObjectMapper mapper = new ObjectMapper();

    public OidcKeyService(
            @Value("${OIDC_RSA_PRIVATE_KEY_B64:}") String privateKeyB64,
            @Value("${OIDC_KEY_ID:blog-oidc-1}") String kid) {
        this.kid = kid == null || kid.isBlank() ? "blog-oidc-1" : kid.trim();
        RSAPrivateKey priv;
        RSAPublicKey pub;
        if (privateKeyB64 != null && !privateKeyB64.isBlank()) {
            try {
                byte[] der = Base64.getDecoder().decode(privateKeyB64.replaceAll("\\s+", ""));
                KeyFactory kf = KeyFactory.getInstance("RSA");
                priv = (RSAPrivateKey) kf.generatePrivate(new PKCS8EncodedKeySpec(der));
                if (!(priv instanceof RSAPrivateCrtKey crt)) {
                    throw new IllegalStateException("OIDC_RSA_PRIVATE_KEY_B64 must be an RSA CRT private key");
                }
                pub = (RSAPublicKey) kf.generatePublic(new RSAPublicKeySpec(crt.getModulus(), crt.getPublicExponent()));
            } catch (Exception e) {
                throw new IllegalStateException("OIDC_RSA_PRIVATE_KEY_B64 invalid", e);
            }
        } else {
            try {
                KeyPairGenerator gen = KeyPairGenerator.getInstance("RSA");
                gen.initialize(2048);
                KeyPair pair = gen.generateKeyPair();
                priv = (RSAPrivateKey) pair.getPrivate();
                pub = (RSAPublicKey) pair.getPublic();
            } catch (Exception e) {
                throw new IllegalStateException("generate OIDC RSA key failed", e);
            }
        }
        this.privateKey = priv;
        this.publicKey = pub;
    }

    public String getKid() {
        return kid;
    }

    public RSAPublicKey getPublicKey() {
        return publicKey;
    }

    public Map<String, Object> jwks() {
        Map<String, Object> key = new LinkedHashMap<>();
        key.put("kty", "RSA");
        key.put("use", "sig");
        key.put("alg", "RS256");
        key.put("kid", kid);
        key.put("n", b64(unsigned(publicKey.getModulus())));
        key.put("e", b64(unsigned(publicKey.getPublicExponent())));
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("keys", List.of(key));
        return out;
    }

    /** Sign claims as a compact RS256 JWT with {@code kid} in the header. */
    public String signJwt(Map<String, Object> claims) {
        try {
            Map<String, Object> header = new LinkedHashMap<>();
            header.put("alg", "RS256");
            header.put("typ", "JWT");
            header.put("kid", kid);
            String h = b64(mapper.writeValueAsBytes(header));
            String p = b64(mapper.writeValueAsBytes(claims));
            String signingInput = h + "." + p;
            Signature signature = Signature.getInstance("SHA256withRSA");
            signature.initSign(privateKey);
            signature.update(signingInput.getBytes(StandardCharsets.US_ASCII));
            return signingInput + "." + b64(signature.sign());
        } catch (Exception e) {
            throw new IllegalStateException("sign OIDC id_token failed", e);
        }
    }

    private static byte[] unsigned(BigInteger value) {
        byte[] bytes = value.toByteArray();
        if (bytes.length > 1 && bytes[0] == 0) {
            return Arrays.copyOfRange(bytes, 1, bytes.length);
        }
        return bytes;
    }

    private static String b64(byte[] bytes) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }
}
