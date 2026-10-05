package com.fabdefense.server.admin;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.econ.ProgressPresets;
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
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 계정 진행 보기·초기화·프리셋 (구현사항 295). 보호는 AdminGuard (258 §3-2 — 루프백 또는 관리 포트 + 토큰).
 * 게임 프로토콜(meta 요청)에는 없다. 바꾸는 요청은 몸의 confirm이 주소의 계정 id와 같아야 한다 (화면에서 id를 다시 친다).
 * 운영자 기록 표가 아직 없어 INFO 로그로 남긴다 (295 §5).
 */
@RestController
@RequestMapping("/admin/progress")
public class AdminProgressController {
    private static final Logger log = LoggerFactory.getLogger(AdminProgressController.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();
    static final int MAX_BODY_BYTES = 1024;

    private final Economy economy;
    private final AccountStore store;
    private final ProgressPresets presets;
    private final AdminGuard guard;

    @Autowired
    public AdminProgressController(Economy economy, AccountStore store, MetaData data, AdminProperties props) {
        this(economy, store, ProgressPresets.load(data), props);
    }

    AdminProgressController(Economy economy, AccountStore store, ProgressPresets presets, AdminProperties props) {
        this.economy = economy;
        this.store = store;
        this.presets = presets;
        this.guard = new AdminGuard(props);
    }

    /** 프리셋 목록 (값 없이 이름·요약만) */
    @GetMapping("/presets")
    public ResponseEntity<Map<String, Object>> presets(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        List<Map<String, Object>> list = new ArrayList<>();
        for (ProgressPresets.Preset p : presets.list()) {
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("name", p.name());
            m.put("label", p.label());
            m.put("kind", p.kind());
            m.put("day", p.day());
            m.put("gold", p.gold());
            m.put("diamonds", p.diamonds());
            m.put("cores", p.cores());
            m.put("pass_premium", p.passPremium());
            m.put("summary", p.summary());
            list.add(m);
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("presets", list);
        out.put("source", presets.source());
        return ResponseEntity.ok(out);
    }

    /** 계정 요약 (295 §2) */
    @GetMapping("/{id}")
    public ResponseEntity<Map<String, Object>> view(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        if (!AdminAccountController.validId(id)) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        if (store.secretHash(id) == null) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no account"));
        }
        return ResponseEntity.ok(view(id));
    }

    private Map<String, Object> view(String id) {
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("account", id);
        out.put("identities", store.identities(id));
        out.put("profile", economy.adminSummary(id)); // 프로필이 아직 없으면 null
        Map<String, Object> flags = new LinkedHashMap<>();
        flags.put("refunds", store.refundCount(id));
        flags.put("flags", store.flagCount(id));
        flags.put("unverified", store.unverified(id));
        out.put("flags", flags);
        List<AccountStore.StoredPurchase> ps = store.purchasesOf(id, AdminPurchaseController.LIST_LIMIT);
        long revoked = ps.stream().filter(p -> p.revokedAt() != null).count();
        out.put("purchases", Map.of("count", ps.size(), "revoked", revoked));
        return out;
    }

    /** 진행 초기화 (295 §3-1). 몸 {"confirm": 계정 id} */
    @PostMapping("/{id}/reset")
    public ResponseEntity<Map<String, Object>> reset(HttpServletRequest req, @PathVariable String id) {
        return change(req, id, false);
    }

    /** 프리셋 적용 (295 §3-2). 몸 {"preset": 이름, "confirm": 계정 id} */
    @PostMapping("/{id}/preset")
    public ResponseEntity<Map<String, Object>> preset(HttpServletRequest req, @PathVariable String id) {
        return change(req, id, true);
    }

    private ResponseEntity<Map<String, Object>> change(HttpServletRequest req, String id, boolean withPreset) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        String noted = withPreset ? "progress.preset" : "progress.reset";
        AdminActions.note(req, noted, id, "");
        if (!AdminAccountController.validId(id)) {
            return ResponseEntity.badRequest().body(Map.of("error", "id"));
        }
        JsonNode body;
        try {
            body = readJson(req);
        } catch (IOException | RuntimeException e) {
            body = null;
        }
        if (body == null || !body.isObject()) {
            return ResponseEntity.badRequest().body(Map.of("error", "body"));
        }
        JsonNode confirm = body.get("confirm");
        if (confirm == null || !confirm.isString() || !confirm.asString().equals(id)) {
            return ResponseEntity.badRequest().body(Map.of("error", "confirm"));
        }
        ProgressPresets.Preset preset = null;
        if (withPreset) {
            JsonNode name = body.get("preset");
            preset = name != null && name.isString() ? presets.get(name.asString()) : null;
            AdminActions.note(req, noted, id, name != null && name.isString() ? name.asString() : "");
            if (preset == null) {
                return ResponseEntity.badRequest().body(Map.of("error", "preset"));
            }
        }
        if (store.secretHash(id) == null) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "no account"));
        }
        String action = withPreset ? "preset" : "reset";
        Economy.Rewritten r;
        try {
            r = withPreset ? economy.adminApplyPreset(id, preset) : economy.adminReset(id);
        } catch (IllegalStateException e) {
            // 다른 노드가 같은 때 저장했거나(rev 충돌) 그사이 지운 계정 — 바뀐 것 없음, 다시 누르면 된다
            log.warn("admin progress {} account {} failed: {}", action, id, e.getMessage());
            return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("error", "conflict"));
        }
        log.info("admin progress {} account {} preset {} → rev {}", action, id,
                preset == null ? "-" : preset.name(), r.rev());
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("action", action);
        out.put("preset", preset == null ? null : preset.name());
        out.put("rev", r.rev());
        out.put("view", view(id));
        return ResponseEntity.ok(out);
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
