package com.fabdefense.server.admin;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.GoogleVoidedPoller;
import com.fabdefense.server.game.AccountStore;
import jakarta.servlet.http.HttpServletRequest;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 운영자 재생 확인 보기 (구현사항 289 §13): 기다리는 줄 수, 확인 못 한(error) 줄, 구글 무효 구매 조회 상태.
 * 보호는 AdminGuard (258 §3-2).
 */
@RestController
public class AdminAuditController {
    static final int LIST_LIMIT = 100;

    private final Economy economy;
    private final AccountStore store;
    private final GoogleVoidedPoller poller;
    private final AdminGuard guard;

    public AdminAuditController(Economy economy, AccountStore store, GoogleVoidedPoller poller, AdminProperties props) {
        this.economy = economy;
        this.store = store;
        this.poller = poller;
        this.guard = new AdminGuard(props);
    }

    @GetMapping("/admin/audits")
    public ResponseEntity<Map<String, Object>> audits(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("server_version", economy.serverVersion());
        out.put("pending", store.pendingAudits());
        List<Map<String, Object>> errors = new ArrayList<>();
        for (AccountStore.Audit a : store.auditsWithStatus("error", LIST_LIMIT)) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("match_id", a.matchId());
            m.put("seat", a.seat());
            m.put("account", a.account());
            m.put("reason", a.reason());
            m.put("attempts", a.attempts());
            m.put("created_at", a.createdAt());
            // 보류였던 줄은 reward가 "{}" (지급 안 함), 그 밖은 지급한 뒤 확인 못 함 (계정 unverified 표시)
            boolean paid = !"{}".equals(a.reward());
            m.put("paid", paid);
            m.put("unverified", paid ? store.unverified(a.account()) : null);
            errors.add(m);
        }
        out.put("errors", errors);
        out.put("google_poll", poller == null ? Map.of("enabled", false) : poller.status());
        return ResponseEntity.ok(out);
    }
}
