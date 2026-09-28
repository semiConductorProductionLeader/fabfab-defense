package com.fabdefense.server.econ;

import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * App Store Server Notifications V2 (구현사항 246 §8). 본문 {"signedPayload": JWS}. 서명은 영수증과 같은 확인
 * (AppleReceiptVerifier.verifiedPayload). REFUND·REVOKE → 회수, REFUND_REVERSED → 되돌림, 나머지는 로그.
 * 답: 서명·번들·환경이 틀림 400, 모르는 거래·이미 회수 200, 저장 오류 500 (애플이 다시 보낸다).
 */
@RestController
public class AppleNotificationController {
    private static final Logger log = LoggerFactory.getLogger(AppleNotificationController.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    public static final String PATH = "/iap/apple/notifications";
    static final int MAX_BODY_BYTES = 256 * 1024;

    private final AppleReceiptVerifier verifier;
    private final Economy economy;

    public AppleNotificationController(AppleReceiptVerifier verifier, Economy economy) {
        this.verifier = verifier;
        this.economy = economy;
    }

    @PostMapping(PATH)
    public ResponseEntity<Map<String, Object>> receive(HttpServletRequest req) {
        String body;
        try {
            body = readCapped(req);
        } catch (IOException e) {
            return ResponseEntity.badRequest().body(Map.of("error", "body"));
        }
        if (body == null) {
            return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).body(Map.of("error", "body too large"));
        }
        String signed;
        try {
            JsonNode n = JSON.readTree(body);
            JsonNode sp = n == null ? null : n.get("signedPayload");
            if (sp == null || !sp.isString()) {
                return bad("no signedPayload");
            }
            signed = sp.asString();
        } catch (RuntimeException e) {
            return bad("body not json");
        }
        try {
            return handle(signed);
        } catch (RuntimeException e) {
            // 저장 오류 등: 애플이 다시 보낸다 (같은 알림은 두 번 회수하지 않는다, 246 §3)
            log.error("apple notification failed", e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body(Map.of("error", "server"));
        }
    }

    ResponseEntity<Map<String, Object>> handle(String signed) {
        Map<String, Object> payload = verify(signed);
        if (payload == null) {
            return bad("signature");
        }
        Object type = payload.get("notificationType");
        Object subtype = payload.get("subtype");
        Object uuid = payload.get("notificationUUID");
        if (!(payload.get("data") instanceof Map<?, ?> data)) {
            return bad("no data");
        }
        if (!verifier.bundleId().equals(data.get("bundleId"))) {
            return bad("bundleId " + data.get("bundleId"));
        }
        if (!verifier.acceptsEnvironment(data.get("environment"))) {
            return bad("environment " + data.get("environment"));
        }
        String kind = String.valueOf(type);
        switch (kind) {
            case "REFUND", "REVOKE", "REFUND_REVERSED" -> {
                if (!(data.get("signedTransactionInfo") instanceof String txJws)) {
                    return bad("no signedTransactionInfo");
                }
                Map<String, Object> tx = verify(txJws);
                if (tx == null) {
                    return bad("transaction signature");
                }
                if (!verifier.bundleId().equals(tx.get("bundleId"))) {
                    return bad("transaction bundleId " + tx.get("bundleId"));
                }
                Economy.RefundResult r = apply(kind, tx);
                log.warn("apple notification {} {} {} product {} tx {} → {}", kind, subtype, uuid, tx.get("productId"),
                        tx.get("transactionId"), r);
                return ResponseEntity.ok(Map.of("result", r.name()));
            }
            default -> {
                // CONSUMPTION_REQUEST(소비 정보 보내기는 이월, 246 §12)·REFUND_DECLINED·TEST·구독 알림 등
                log.info("apple notification {} {} {} ({})", kind, subtype, uuid, data.get("environment"));
                return ResponseEntity.ok(Map.of("result", "IGNORED"));
            }
        }
    }

    /** transactionId 키(소모성)를 먼저, 없으면 originalTransactionId 키(비소모성 ad_free, 215 §6-3) */
    private Economy.RefundResult apply(String kind, Map<String, Object> tx) {
        String reason = kind.equals("REVOKE") ? "apple_revoke" : "apple_refund";
        Economy.RefundResult r = Economy.RefundResult.UNKNOWN;
        Object tid = tx.get("transactionId");
        Object otid = tx.get("originalTransactionId");
        for (Object id : new Object[] {tid, otid}) {
            if (!(id instanceof String s) || s.isEmpty() || s.length() > 64 || (id == otid && otid.equals(tid))) {
                continue;
            }
            String key = AppleReceiptVerifier.PREFIX + s;
            r = kind.equals("REFUND_REVERSED") ? economy.restorePurchase(key) : economy.revokePurchase(key, reason);
            if (r != Economy.RefundResult.UNKNOWN) {
                return r;
            }
        }
        return r;
    }

    private Map<String, Object> verify(String jws) {
        try {
            return verifier.verifiedPayload(jws);
        } catch (Exception e) {
            log.info("apple notification jws invalid: {}", e.toString());
            return null;
        }
    }

    private static ResponseEntity<Map<String, Object>> bad(String why) {
        log.warn("apple notification refused: {}", why);
        return ResponseEntity.badRequest().body(Map.of("error", "invalid"));
    }

    private static String readCapped(HttpServletRequest req) throws IOException {
        if (req.getContentLengthLong() > MAX_BODY_BYTES) {
            return null;
        }
        try (InputStream in = req.getInputStream()) {
            byte[] b = in.readNBytes(MAX_BODY_BYTES + 1);
            return b.length > MAX_BODY_BYTES ? null : new String(b, StandardCharsets.UTF_8);
        }
    }
}
