package com.fabdefense.server.admin;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.GoogleVoidedPoller;
import com.fabdefense.server.game.AccountStore;
import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 결제 보기·회수·되돌림 (구현사항 246 §10, 최근 회수 268 §2). 보호는 AdminGuard (179 §3·258 §3-2: 토큰 없으면 404, 루프백 또는 관리 포트 + X-Admin-Token).
 * 스토어 알림을 놓쳤거나 문의로 확인한 환불, 개발 서버의 가짜 결제 시험에 쓴다.
 */
@RestController
@RequestMapping("/admin/purchases")
public class AdminPurchaseController {
    private static final Logger log = LoggerFactory.getLogger(AdminPurchaseController.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    static final int LIST_LIMIT = 100;
    static final int MAX_BODY_BYTES = 4096;

    private final Economy economy;
    private final AccountStore store;
    private final GoogleVoidedPoller poller;
    private final AdminGuard guard;

    public AdminPurchaseController(Economy economy, AccountStore store, GoogleVoidedPoller poller,
            AdminProperties props) {
        this.economy = economy;
        this.store = store;
        this.poller = poller;
        this.guard = new AdminGuard(props);
    }

    @GetMapping
    public ResponseEntity<Map<String, Object>> list(HttpServletRequest req, @RequestParam("account") String account) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        if (!AdminAccountController.validId(account)) {
            return ResponseEntity.badRequest().body(Map.of("error", "account"));
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("account", account);
        out.put("nickname", economy == null ? null : economy.nicknameText(account)); // 272 §3-4: ko 글 또는 null
        out.put("refunds", store.refundCount(account));
        out.put("purchases", rows(store.purchasesOf(account, LIST_LIMIT), false));
        return ResponseEntity.ok(out);
    }

    /** 최근 회수된 결제 (모든 계정, 회수 때 최근 것부터 100줄) — 운영자 페이지 결제·환불 칸 (268 §2-1) */
    @GetMapping("/refunds")
    public ResponseEntity<Map<String, Object>> refunds(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        return ResponseEntity.ok(Map.of("purchases", rows(store.revokedPurchases(LIST_LIMIT), true)));
    }

    private static List<Map<String, Object>> rows(List<AccountStore.StoredPurchase> list, boolean withAccount) {
        List<Map<String, Object>> rows = new ArrayList<>();
        for (AccountStore.StoredPurchase p : list) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("tx", p.receipt());
            if (withAccount) {
                m.put("account", p.account());
            }
            m.put("product", p.product());
            m.put("at", p.at());
            m.put("revoked_at", p.revokedAt());
            m.put("revoke_reason", p.revokeReason());
            m.put("revoke_detail", p.revokeDetail());
            m.put("env", p.env()); // 289 §5: production·sandbox·google·google_test·google_promo·fake (옛 줄 null)
            rows.add(m);
        }
        return rows;
    }

    @PostMapping("/revoke")
    public ResponseEntity<Map<String, Object>> revoke(HttpServletRequest req) {
        return txOp(req, true);
    }

    @PostMapping("/restore")
    public ResponseEntity<Map<String, Object>> restore(HttpServletRequest req) {
        return txOp(req, false);
    }

    /** 구글 무효 구매를 곧바로 한 번 (246 §9) */
    @PostMapping("/google-poll")
    public ResponseEntity<Map<String, Object>> googlePoll(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "purchase.google_poll", "", "");
        if (poller == null || !poller.enabled()) {
            return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("error", "google voided poll off"));
        }
        int n = poller.pollNow();
        if (n < 0) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(Map.of("error", "google api"));
        }
        return ResponseEntity.ok(Map.of("revoked", n));
    }

    private ResponseEntity<Map<String, Object>> txOp(HttpServletRequest req, boolean revoke) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        String action = revoke ? "purchase.revoke" : "purchase.restore";
        AdminActions.note(req, action, "", "");
        JsonNode body;
        try {
            body = readJson(req);
        } catch (IOException | RuntimeException e) {
            return ResponseEntity.badRequest().body(Map.of("error", "body"));
        }
        JsonNode tx = body == null ? null : body.get("tx");
        if (tx == null || !tx.isString() || tx.asString().isEmpty() || tx.asString().length() > 200) {
            return ResponseEntity.badRequest().body(Map.of("error", "tx"));
        }
        String reason = "admin";
        JsonNode r = body.get("reason");
        if (r != null) {
            if (!r.isString() || r.asString().isEmpty() || r.asString().length() > 64) {
                return ResponseEntity.badRequest().body(Map.of("error", "reason"));
            }
            reason = r.asString();
        }
        AdminActions.note(req, action, tx.asString(), revoke ? "reason=" + reason : "");
        Economy.RefundResult result = revoke ? economy.revokePurchase(tx.asString(), reason)
                : economy.restorePurchase(tx.asString());
        AdminActions.note(req, action, tx.asString(), (revoke ? "reason=" + reason + ", " : "") + "result=" + result.name());
        log.info("admin purchase {} {} → {}", revoke ? "revoke" : "restore", tx.asString(), result);
        return ResponseEntity.ok(Map.of("result", result.name()));
    }

    private static JsonNode readJson(HttpServletRequest req) throws IOException {
        if (req.getContentLengthLong() > MAX_BODY_BYTES) {
            return null;
        }
        try (InputStream in = req.getInputStream()) {
            byte[] b = in.readNBytes(MAX_BODY_BYTES + 1);
            return b.length > MAX_BODY_BYTES ? null : JSON.readTree(new String(b, StandardCharsets.UTF_8));
        }
    }
}
