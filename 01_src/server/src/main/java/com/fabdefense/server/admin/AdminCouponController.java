package com.fabdefense.server.admin;

import com.fabdefense.server.coupon.CouponCodes;
import com.fabdefense.server.coupon.CouponStore;
import com.fabdefense.server.econ.MetaData;
import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.LongSupplier;
import java.util.random.RandomGenerator;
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
 * 운영자 쿠폰 (구현사항 280 §3-7): GET 목록, POST 만들기, POST /{id}/active 켜기·끄기. 지우기·고치기는 없다 (258 §8 — 끄고 새로).
 * 보호는 AdminGuard (258 §3-2).
 */
@RestController
@RequestMapping("/admin/coupons")
public class AdminCouponController {
    static final int LIST_LIMIT = 200;
    static final int MAX_BODY_BYTES = 8 * 1024;
    static final int MAX_MEMO = 100;
    static final int MAX_USES = 10_000_000;
    /** 자동 코드가 겹치면 다시 뽑는 횟수 */
    static final int AUTO_TRIES = 5;
    private static final Logger log = LoggerFactory.getLogger(AdminCouponController.class);
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final CouponStore store;
    private final MetaData data;
    private final AdminGuard guard;
    private final LongSupplier nowMs;
    private final RandomGenerator rng;

    @Autowired
    public AdminCouponController(CouponStore store, MetaData data, AdminProperties props) {
        this(store, data, props, System::currentTimeMillis, new SecureRandom());
    }

    AdminCouponController(CouponStore store, MetaData data, AdminProperties props, LongSupplier nowMs,
            RandomGenerator rng) {
        this.store = store;
        this.data = data;
        this.guard = new AdminGuard(props);
        this.nowMs = nowMs;
        this.rng = rng;
    }

    @GetMapping
    public ResponseEntity<Map<String, Object>> list(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        List<Map<String, Object>> out = store.recent(LIST_LIMIT).stream().map(AdminCouponController::view).toList();
        return ResponseEntity.ok(Map.of("coupons", out, "now", nowMs.getAsLong() / 1000));
    }

    static Map<String, Object> view(CouponStore.Coupon c) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", "c" + c.id());
        m.put("code", c.code());
        m.put("memo", c.memo());
        m.put("items", c.items());
        m.put("starts", c.startsAt());
        m.put("ends", c.endsAt());
        m.put("max_uses", c.maxUses());
        m.put("used", c.used());
        m.put("active", c.active());
        m.put("created", c.createdAt());
        return m;
    }

    @PostMapping
    public ResponseEntity<Map<String, Object>> create(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "coupon.create", "", "");
        JsonNode b = body(req);
        if (b == null) {
            return err(HttpStatus.BAD_REQUEST, "json");
        }
        long now = nowMs.getAsLong() / 1000;
        // 코드: 비면 자동
        JsonNode codeNode = b.get("code");
        if (codeNode != null && !codeNode.isNull() && !codeNode.isString()) {
            return err(HttpStatus.BAD_REQUEST, "code");
        }
        String rawCode = codeNode == null || codeNode.isNull() ? "" : codeNode.asString().strip();
        String code = null;
        if (!rawCode.isEmpty()) {
            code = CouponCodes.normalize(rawCode);
            if (code == null) {
                return err(HttpStatus.BAD_REQUEST, "code: 4~20 letters/digits");
            }
        }
        JsonNode memoNode = b.get("memo");
        String memo = memoNode == null || memoNode.isNull() ? "" : memoNode.isString() ? memoNode.asString().strip() : null;
        if (memo == null || memo.length() > MAX_MEMO) {
            return err(HttpStatus.BAD_REQUEST, "memo");
        }
        String items;
        try {
            items = MailAdmin.parseItems(b.get("items"), data);
        } catch (MailAdmin.Invalid e) {
            return err(HttpStatus.BAD_REQUEST, e.getMessage());
        }
        if (b.get("items").isEmpty()) {
            return err(HttpStatus.BAD_REQUEST, "items: at least one");
        }
        Long starts = nonNegative(b.get("starts"));
        Long ends = nonNegative(b.get("ends"));
        Long maxUses = nonNegative(b.get("max_uses"));
        if (starts == null) {
            return err(HttpStatus.BAD_REQUEST, "starts");
        }
        if (starts == 0) {
            starts = now;
        }
        if (ends == null || ends > 0 && ends <= starts) {
            return err(HttpStatus.BAD_REQUEST, "ends");
        }
        if (maxUses == null || maxUses > MAX_USES) {
            return err(HttpStatus.BAD_REQUEST, "max_uses");
        }
        String limits = "starts=" + starts + ", ends=" + ends + ", max_uses=" + maxUses
                + (memo.isEmpty() ? "" : ", memo=" + memo);
        AdminActions.note(req, "coupon.create", code == null ? "(auto)" : code,
                "items=" + AdminActions.items(items) + ", " + limits);
        long id = 0;
        if (code != null) {
            id = store.create(code, memo, items, starts, ends, maxUses.intValue(), now);
            if (id == 0) {
                return err(HttpStatus.CONFLICT, "code exists");
            }
        } else {
            for (int i = 0; i < AUTO_TRIES && id == 0; i++) {
                code = CouponCodes.generate(rng);
                id = store.create(code, memo, items, starts, ends, maxUses.intValue(), now);
            }
            if (id == 0) {
                return err(HttpStatus.CONFLICT, "code exists");
            }
        }
        AdminActions.note(req, "coupon.create", code, "c" + id + ", items=" + AdminActions.items(items) + ", " + limits);
        log.info("admin coupon c{} created ({})", id, code);
        return ResponseEntity.ok(Map.of("id", "c" + id, "code", code));
    }

    @PostMapping("/{id}/active")
    public ResponseEntity<Map<String, Object>> active(HttpServletRequest req, @PathVariable String id) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "coupon.active", id, "");
        long n;
        try {
            n = Long.parseLong(id.startsWith("c") ? id.substring(1) : id);
        } catch (NumberFormatException e) {
            return err(HttpStatus.BAD_REQUEST, "id");
        }
        JsonNode b = body(req);
        if (b == null || !b.path("active").isBoolean()) {
            return err(HttpStatus.BAD_REQUEST, "active");
        }
        boolean on = b.get("active").asBoolean();
        AdminActions.note(req, "coupon.active", id, "active=" + on);
        if (!store.setActive(n, on)) {
            return err(HttpStatus.NOT_FOUND, "no such coupon");
        }
        log.info("admin coupon c{} {}", n, on ? "enabled" : "disabled");
        return ResponseEntity.ok(Map.of("id", "c" + n, "active", on));
    }

    private static Long nonNegative(JsonNode n) {
        if (n == null || n.isNull()) {
            return 0L;
        }
        if (!n.isIntegralNumber() || !n.canConvertToLong() || n.asLong() < 0) {
            return null;
        }
        return n.asLong();
    }

    private static ResponseEntity<Map<String, Object>> err(HttpStatus st, String msg) {
        return ResponseEntity.status(st).body(Map.of("error", msg));
    }

    /** JSON 객체 몸 (8KB까지). 틀리면 null */
    private static JsonNode body(HttpServletRequest req) {
        try {
            if (req.getContentLengthLong() > MAX_BODY_BYTES) {
                return null;
            }
            byte[] raw;
            try (InputStream in = req.getInputStream()) {
                raw = in.readNBytes(MAX_BODY_BYTES + 1);
            }
            if (raw.length > MAX_BODY_BYTES) {
                return null;
            }
            JsonNode b = JSON.readTree(new String(raw, StandardCharsets.UTF_8));
            return b != null && b.isObject() ? b : null;
        } catch (IOException | RuntimeException e) {
            return null;
        }
    }
}
