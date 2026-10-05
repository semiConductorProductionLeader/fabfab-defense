package com.fabdefense.server.admin;

import jakarta.servlet.http.HttpServletRequest;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * 운영자 동작 기록 읽기 (구현사항 305 §3-3): GET /admin/actions?before=&limit= — 최신부터, 읽기만. 보호는 AdminGuard (258 §3-2).
 * 289의 /admin/audits(판 보상 재생 확인)와 다른 것.
 */
@RestController
public class AdminActionController {
    static final int DEFAULT_LIMIT = 50;

    private final AdminActionLog store;
    private final AdminGuard guard;

    public AdminActionController(AdminActionLog store, AdminProperties props) {
        this.store = store;
        this.guard = new AdminGuard(props);
    }

    @GetMapping("/admin/actions")
    public ResponseEntity<Map<String, Object>> list(HttpServletRequest req,
            @RequestParam(value = "before", required = false) Long before,
            @RequestParam(value = "limit", required = false) Integer limit) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        int n = Math.max(1, Math.min(AdminActionLog.MAX_LIST, limit == null ? DEFAULT_LIMIT : limit));
        List<AdminActionLog.Row> got = store.list(before, n);
        List<Map<String, Object>> rows = new ArrayList<>();
        for (AdminActionLog.Row r : got) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("id", r.id());
            m.put("at_ms", r.atMs());
            m.put("node", r.node());
            m.put("actor", r.actor());
            m.put("via", r.via());
            m.put("ip", r.ip());
            m.put("method", r.method());
            m.put("path", r.path());
            m.put("action", r.action());
            m.put("target", r.target());
            m.put("detail", r.detail());
            m.put("status", r.status());
            rows.add(m);
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("rows", rows);
        // 다음 쪽: 꽉 찼으면 마지막 id, 덜 찼으면 끝 (null)
        out.put("next_before", got.size() == n ? got.get(got.size() - 1).id() : null);
        return ResponseEntity.ok(out);
    }
}
