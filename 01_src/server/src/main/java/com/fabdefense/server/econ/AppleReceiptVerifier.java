package com.fabdefense.server.econ;

import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSObject;
import com.nimbusds.jose.crypto.ECDSAVerifier;
import com.nimbusds.jose.util.Base64;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.security.cert.CertPathValidator;
import java.security.cert.CertificateFactory;
import java.security.cert.PKIXParameters;
import java.security.cert.TrustAnchor;
import java.security.cert.X509Certificate;
import java.security.interfaces.ECPublicKey;
import java.util.Arrays;
import java.util.Date;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * StoreKit 2 서명된 거래(JWS) 확인 (구현사항 215 §6-3). 온라인 호출 없이 애플 공식 라이브러리의 SignedDataVerifier와 같은 순서:
 * ES256 + x5c 3장 → 뿌리 = 번들한 Apple Root CA G3 (바이트 같음) → PKIX 경로(기준 시각 signedDate, 폐지 확인 끔) →
 * 잎·중간 OID → 서명 → 내용(bundleId·productId·type·environment·revocationDate).
 * 영수증 = "apple:" 뒤의 JWS. 거래 키 = "apple:" + transactionId (비소모성은 originalTransactionId).
 */
public final class AppleReceiptVerifier implements ReceiptVerifier {
    private static final Logger log = LoggerFactory.getLogger(AppleReceiptVerifier.class);
    public static final String PREFIX = "apple:";
    /** 애플 앱스토어 영수증 서명 잎 인증서 표시 */
    static final String LEAF_OID = "1.2.840.113635.100.6.11.1";
    /** 애플 WWDR 중간 인증서 표시 */
    static final String INTERMEDIATE_OID = "1.2.840.113635.100.6.2.1";
    static final String ROOT_RESOURCE = "/apple/AppleRootCA-G3.cer";

    private final X509Certificate trustedRoot;
    private final String bundleId;
    private final Set<String> environments;
    private final StoreCatalog catalog;

    public AppleReceiptVerifier(X509Certificate trustedRoot, String bundleId, List<String> environments,
            StoreCatalog catalog) {
        this.trustedRoot = trustedRoot;
        this.bundleId = bundleId;
        this.environments = Set.copyOf(environments.stream().map(String::trim).filter(s -> !s.isEmpty()).toList());
        this.catalog = catalog;
    }

    /** 번들한 진짜 뿌리 인증서로 */
    public static AppleReceiptVerifier fromProperties(IapProperties p, StoreCatalog catalog) {
        return new AppleReceiptVerifier(bundledRoot(), p.appleBundleId(), p.appleEnvironments(), catalog);
    }

    public static X509Certificate bundledRoot() {
        try (InputStream in = AppleReceiptVerifier.class.getResourceAsStream(ROOT_RESOURCE)) {
            if (in == null) {
                throw new IllegalStateException("missing " + ROOT_RESOURCE);
            }
            return cert(in.readAllBytes());
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        } catch (java.security.cert.CertificateException e) {
            throw new IllegalStateException(e);
        }
    }

    @Override
    public Verdict verify(String product, String receipt) {
        if (!receipt.startsWith(PREFIX)) {
            return Verdict.INVALID;
        }
        List<StoreCatalog.Entry> entries = catalog.entries(product);
        if (entries.isEmpty()) {
            return Verdict.INVALID;
        }
        try {
            String[] tx = check(entries, receipt.substring(PREFIX.length()));
            return tx == null ? Verdict.INVALID : Verdict.ok(PREFIX + tx[0], tx[1]);
        } catch (Exception e) {
            // 깨진 글자·인증서·서명: 모두 틀린 영수증
            log.info("apple receipt invalid: {}", e.toString());
            return Verdict.INVALID;
        }
    }

    /**
     * 애플이 서명한 JWS(거래·서버 알림 모두)의 사슬·서명 확인 (215 §6-3, 246 §8-1). 맞으면 내용, 아니면 null (까닭은 로그).
     * 내용 검사(번들·상품·환경)는 부른 쪽이 한다. 깨진 글자는 예외
     */
    public Map<String, Object> verifiedPayload(String jws) throws Exception {
        JWSObject obj = JWSObject.parse(jws);
        if (!JWSAlgorithm.ES256.equals(obj.getHeader().getAlgorithm())) {
            return reject("alg " + obj.getHeader().getAlgorithm());
        }
        List<Base64> x5c = obj.getHeader().getX509CertChain();
        if (x5c == null || x5c.size() != 3) {
            return reject("x5c size " + (x5c == null ? 0 : x5c.size()));
        }
        X509Certificate leaf = cert(x5c.get(0).decode());
        X509Certificate intermediate = cert(x5c.get(1).decode());
        X509Certificate root = cert(x5c.get(2).decode());
        if (!Arrays.equals(root.getEncoded(), trustedRoot.getEncoded())) {
            return reject("root is not Apple Root CA G3");
        }
        Map<String, Object> payload = obj.getPayload().toJSONObject();
        if (payload == null) {
            return reject("payload not json");
        }
        Object signedDate = payload.get("signedDate");
        Date at = signedDate instanceof Number n ? new Date(n.longValue()) : new Date();
        CertificateFactory cf = CertificateFactory.getInstance("X.509");
        PKIXParameters params = new PKIXParameters(Set.of(new TrustAnchor(trustedRoot, null)));
        params.setRevocationEnabled(false);
        params.setDate(at);
        CertPathValidator.getInstance("PKIX").validate(cf.generateCertPath(List.of(leaf, intermediate)), params);
        if (leaf.getExtensionValue(LEAF_OID) == null) {
            return reject("leaf OID missing");
        }
        if (intermediate.getExtensionValue(INTERMEDIATE_OID) == null) {
            return reject("intermediate OID missing");
        }
        if (!(leaf.getPublicKey() instanceof ECPublicKey key) || !obj.verify(new ECDSAVerifier(key))) {
            return reject("signature");
        }
        return payload;
    }

    public String bundleId() {
        return bundleId;
    }

    /** 받는 환경인가 (Production·Sandbox, 설정) */
    public boolean acceptsEnvironment(Object env) {
        return env instanceof String e && environments.contains(e);
    }

    /** 맞으면 {거래 id, 환경 production·sandbox}, 아니면 null (까닭은 로그) */
    private String[] check(List<StoreCatalog.Entry> entries, String jws) throws Exception {
        Map<String, Object> payload = verifiedPayload(jws);
        if (payload == null) {
            return null;
        }
        if (!bundleId.equals(payload.get("bundleId"))) {
            return reject("bundleId " + payload.get("bundleId"));
        }
        // 이 게임 상품의 스토어 상품 중 하나여야 한다 (여럿일 수 있다, 215 §2-1)
        StoreCatalog.Entry entry = null;
        for (StoreCatalog.Entry e : entries) {
            if (e.storeId().equals(payload.get("productId"))) {
                entry = e;
            }
        }
        if (entry == null) {
            return reject("productId " + payload.get("productId") + " not for " + entries.get(0).id());
        }
        // 상품 종류 (앱스토어 커넥트에 등록한 유형 = 표의 type, 215 §2-2)
        if (!entry.appleType().equals(payload.get("type"))) {
            return reject("type " + payload.get("type") + " != " + entry.appleType());
        }
        Object env = payload.get("environment");
        if (!(env instanceof String e) || !environments.contains(e)) {
            return reject("environment " + env);
        }
        if (payload.get("revocationDate") != null) {
            return reject("revoked");
        }
        // 비소모성은 처음 거래 id로 묶는다: 같은 광고 건너뛰기가 새 거래 id로 다시 와도 한 번만 (최종 리뷰 M3)
        String txField = entry.consumable() ? "transactionId" : "originalTransactionId";
        Object tx = payload.get(txField);
        if (tx == null && !entry.consumable()) {
            tx = payload.get("transactionId");
        }
        if (!(tx instanceof String id) || id.isEmpty() || id.length() > 64) {
            return reject(txField + " " + tx);
        }
        return new String[] {id, "Sandbox".equals(env) ? "sandbox" : "production"};
    }

    private static <T> T reject(String why) {
        log.info("apple receipt invalid: {}", why);
        return null;
    }

    private static X509Certificate cert(byte[] der) throws java.security.cert.CertificateException {
        return (X509Certificate) CertificateFactory.getInstance("X.509").generateCertificate(new ByteArrayInputStream(der));
    }
}
