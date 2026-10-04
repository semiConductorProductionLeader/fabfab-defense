package com.fabdefense.server.econ;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.nimbusds.jose.JOSEObjectType;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.JWSObject;
import com.nimbusds.jose.Payload;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jose.util.Base64;
import java.io.ByteArrayInputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyFactory;
import java.security.MessageDigest;
import java.security.cert.CertificateFactory;
import java.security.cert.X509Certificate;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

/**
 * 애플 JWS 확인 (215 §6-3). 시험용 사슬(src/test/resources/iap, make_chain.py로 만든 가짜 뿌리·중간·잎)을 뿌리로 믿게 해서 확인한다.
 */
class AppleReceiptVerifierTest {
    static final String BUNDLE = "com.factoryjam.fabfabdefense";
    static final StoreCatalog CATALOG = StoreCatalog.load(Path.of("../client/data"));

    static byte[] res(String name) throws Exception {
        return Files.readAllBytes(Path.of("src/test/resources/iap", name));
    }

    static X509Certificate cert(String name) throws Exception {
        return (X509Certificate) CertificateFactory.getInstance("X.509")
                .generateCertificate(new ByteArrayInputStream(res(name)));
    }

    static ECPrivateKey key(String name) throws Exception {
        return (ECPrivateKey) KeyFactory.getInstance("EC").generatePrivate(new PKCS8EncodedKeySpec(res(name)));
    }

    static AppleReceiptVerifier verifier() throws Exception {
        return new AppleReceiptVerifier(cert("root.der"), BUNDLE, List.of("Production", "Sandbox"), CATALOG);
    }

    static Map<String, Object> payload(String product, String type) {
        Map<String, Object> m = new HashMap<>();
        m.put("transactionId", "2000000123456789");
        m.put("originalTransactionId", "2000000123456789");
        m.put("bundleId", BUNDLE);
        m.put("productId", "com.factoryjam.fabfabdefense." + product);
        m.put("type", type);
        m.put("environment", "Sandbox");
        m.put("signedDate", System.currentTimeMillis());
        m.put("purchaseDate", System.currentTimeMillis());
        m.put("quantity", 1);
        return m;
    }

    static String jws(Map<String, Object> payload, String signKey, String... chain) throws Exception {
        List<Base64> x5c = new java.util.ArrayList<>();
        for (String c : chain) {
            x5c.add(Base64.encode(res(c)));
        }
        JWSObject o = new JWSObject(new JWSHeader.Builder(JWSAlgorithm.ES256).type(JOSEObjectType.JWT)
                .x509CertChain(x5c).build(), new Payload(payload));
        o.sign(new ECDSASigner(key(signKey)));
        return "apple:" + o.serialize();
    }

    static String good(Map<String, Object> payload) throws Exception {
        return jws(payload, "leaf.key.der", "leaf.der", "inter.der", "root.der");
    }

    static ReceiptVerifier.Verdict check(String product, String receipt) throws Exception {
        return verifier().verify(product, receipt);
    }

    @Test
    void validConsumable() throws Exception {
        ReceiptVerifier.Verdict v = check("diamonds_s", good(payload("diamonds_s", "Consumable")));
        assertEquals(ReceiptVerifier.Status.OK, v.status());
        assertEquals("apple:2000000123456789", v.txKey());
        // 289 §5: 결제 환경
        assertEquals("sandbox", v.env());
        assertTrue(v.sandbox());
        Map<String, Object> prod = payload("diamonds_s", "Consumable");
        prod.put("environment", "Production");
        assertEquals("production", check("diamonds_s", good(prod)).env());
        assertNull(check("diamonds_s", good(prod)).storeId(), "애플은 서버 확인이 없다");
    }

    @Test
    void productTypesFollowCatalog() throws Exception {
        assertEquals(ReceiptVerifier.Status.OK,
                check("ad_free", good(payload("ad_free", "Non-Consumable"))).status());
        // 패스는 애플에서도 소모성 (215 §2-3)
        assertEquals(ReceiptVerifier.Status.OK, check("pass_premium", good(payload("pass_premium", "Consumable"))).status());
        assertEquals(ReceiptVerifier.Verdict.INVALID,
                check("pass_premium", good(payload("pass_premium", "Non-Renewing Subscription"))));
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(payload("diamonds_s", "Non-Consumable"))));
    }

    /** 215 §2-1: 한 게임 상품에 스토어 상품 여럿 — 어느 것으로 샀든 받고, 유형은 그 줄의 것 */
    @Test
    void severalStoreIdsPerProduct() throws Exception {
        StoreCatalog c = new StoreCatalog(BUNDLE, List.of(
                new StoreCatalog.Entry("pass_premium", BUNDLE + ".pass_premium2", "non_renewing"),
                new StoreCatalog.Entry("pass_premium", BUNDLE + ".pass_premium", "consumable")));
        AppleReceiptVerifier v = new AppleReceiptVerifier(cert("root.der"), BUNDLE, List.of("Sandbox"), c);
        assertEquals(ReceiptVerifier.Status.OK,
                v.verify("pass_premium", good(payload("pass_premium2", "Non-Renewing Subscription"))).status());
        assertEquals(ReceiptVerifier.Status.OK, v.verify("pass_premium", good(payload("pass_premium", "Consumable"))).status());
        assertEquals(ReceiptVerifier.Verdict.INVALID,
                v.verify("pass_premium", good(payload("pass_premium2", "Consumable"))), "유형은 그 스토어 상품의 것");
        assertEquals(ReceiptVerifier.Verdict.INVALID, v.verify("pass_premium", good(payload("diamonds_s", "Consumable"))));
    }

    /** 최종 리뷰 M3: 비소모성은 처음 거래 id가 키 — 새 거래 id로 다시 와도 같은 키 */
    @Test
    void nonConsumableKeyedByOriginalTransaction() throws Exception {
        Map<String, Object> p = payload("ad_free", "Non-Consumable");
        p.put("transactionId", "2000000999999999");
        assertEquals("apple:2000000123456789", check("ad_free", good(p)).txKey());
        p = payload("diamonds_s", "Consumable");
        p.put("transactionId", "2000000999999999");
        assertEquals("apple:2000000999999999", check("diamonds_s", good(p)).txKey(), "소모성은 거래마다");
    }

    @Test
    void payloadMismatchInvalid() throws Exception {
        Map<String, Object> p = payload("diamonds_s", "Consumable");
        p.put("bundleId", "com.other.app");
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(p)));
        // 다른 상품 영수증
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(payload("diamonds_m", "Consumable"))));
        p = payload("diamonds_s", "Consumable");
        p.put("environment", "Xcode");
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(p)));
        p = payload("diamonds_s", "Consumable");
        p.put("revocationDate", System.currentTimeMillis());
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(p)));
        p = payload("diamonds_s", "Consumable");
        p.remove("transactionId");
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(p)));
    }

    @Test
    void environmentsConfigurable() throws Exception {
        AppleReceiptVerifier prodOnly = new AppleReceiptVerifier(cert("root.der"), BUNDLE, List.of("Production"),
                CATALOG);
        assertEquals(ReceiptVerifier.Verdict.INVALID,
                prodOnly.verify("diamonds_s", good(payload("diamonds_s", "Consumable"))));
        Map<String, Object> p = payload("diamonds_s", "Consumable");
        p.put("environment", "Production");
        assertEquals(ReceiptVerifier.Status.OK, prodOnly.verify("diamonds_s", good(p)).status());
    }

    @Test
    void chainProblemsInvalid() throws Exception {
        Map<String, Object> p = payload("diamonds_s", "Consumable");
        // 다른 뿌리 사슬 (스스로 만든 인증서)
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s",
                jws(p, "otherleaf.key.der", "otherleaf.der", "otherinter.der", "otherroot.der")));
        // 뿌리 자리에 진짜 뿌리를 넣어도 사슬이 이어지지 않으면
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s",
                jws(p, "otherleaf.key.der", "otherleaf.der", "otherinter.der", "root.der")));
        // 잎 표시 OID 없음
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s",
                jws(p, "leafnooid.key.der", "leafnooid.der", "inter.der", "root.der")));
        // 잎이 아닌 다른 키로 서명
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s",
                jws(p, "otherleaf.key.der", "leaf.der", "inter.der", "root.der")));
        // x5c 두 장
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", jws(p, "leaf.key.der", "leaf.der", "inter.der")));
        // 중간 자리에 잎
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s",
                jws(p, "leaf.key.der", "leaf.der", "leaf.der", "root.der")));
    }

    @Test
    void signedDateOutsideValidityInvalid() throws Exception {
        Map<String, Object> p = payload("diamonds_s", "Consumable");
        p.put("signedDate", 946684800000L); // 2000년: 시험 인증서 유효 기간 전
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", good(p)));
    }

    @Test
    void garbageInvalid() throws Exception {
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", "apple:not.a.jws"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", "apple:"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", "google:abc"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("nope", good(payload("diamonds_s", "Consumable"))));
        // 서명 부분을 바꿈
        String r = good(payload("diamonds_s", "Consumable"));
        assertEquals(ReceiptVerifier.Verdict.INVALID, check("diamonds_s", r.substring(0, r.length() - 4) + "AAAA"));
    }

    @Test
    void bundledRootIsAppleRootCaG3() throws Exception {
        X509Certificate root = AppleReceiptVerifier.bundledRoot();
        String sha = HexFormat.of().withUpperCase().formatHex(MessageDigest.getInstance("SHA-256").digest(root.getEncoded()));
        assertEquals("63343ABFB89A6A03EBB57E9B3F5FA7BE7C4F5C756F3017B3A8C488C3653E9179", sha);
        // 진짜 뿌리로는 시험 사슬이 통과하지 않는다
        AppleReceiptVerifier real = new AppleReceiptVerifier(root, BUNDLE, List.of("Sandbox"), CATALOG);
        assertEquals(ReceiptVerifier.Verdict.INVALID, real.verify("diamonds_s", good(payload("diamonds_s", "Consumable"))));
    }
}
