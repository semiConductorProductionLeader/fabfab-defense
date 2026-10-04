package com.fabdefense.server.admin;

import com.fabdefense.server.appver.AppVersionProperties;
import com.fabdefense.server.appver.AppVersions;
import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.function.LongSupplier;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 앱 버전 정책 (구현사항 291 §4-4): GET 보기, POST 네 칸 저장, DELETE 환경 변수로 되돌리기. 보호는 AdminGuard (258 §3-2).
 */
@RestController
@RequestMapping("/admin/app-versions")
public class AdminAppVersionController {
    static final int MAX_BODY_BYTES = 2 * 1024;
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final AppVersions versions;
    private final AdminGuard guard;
    private final LongSupplier nowMs;
    private final long refreshMs;

    @Autowired
    public AdminAppVersionController(AppVersions versions, AdminProperties props,
            AppVersionProperties appProps) {
        this(versions, props, System::currentTimeMillis, appProps.refreshMs());
    }

    AdminAppVersionController(AppVersions versions, AdminProperties props, LongSupplier nowMs, long refreshMs) {
        this.versions = versions;
        this.guard = new AdminGuard(props);
        this.nowMs = nowMs;
        this.refreshMs = refreshMs;
    }

    @GetMapping
    public ResponseEntity<Map<String, Object>> get(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        return ResponseEntity.ok(view());
    }

    @PostMapping
    public ResponseEntity<Map<String, Object>> save(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        JsonNode b = body(req);
        if (b == null) {
            return err("json");
        }
        Map<String, String> values = new LinkedHashMap<>();
        for (String k : AppVersions.keys()) {
            String[] pf = k.split("\\.");
            JsonNode p = b.get(pf[0]);
            JsonNode v = p == null || !p.isObject() ? null : p.get(pf[1]);
            if (v == null || !v.isString()) {
                return err(k + ": string required");
            }
            values.put(k, v.asString().strip());
        }
        String bad = AppVersions.check(values);
        if (bad != null) {
            return err(bad);
        }
        versions.save(values, nowMs.getAsLong() / 1000);
        return ResponseEntity.ok(view());
    }

    @DeleteMapping
    public ResponseEntity<Map<String, Object>> reset(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        versions.reset();
        return ResponseEntity.ok(view());
    }

    private Map<String, Object> view() {
        AppVersions.View v = versions.view();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("effective", nest(v.effective(), true));
        out.put("env", nest(v.env(), true));
        out.put("db", nest(v.db(), false));
        out.put("updated_at", v.updatedAt());
        out.put("refresh_ms", refreshMs);
        return out;
    }

    /** "ios.min" → {ios: {min}}. all이면 빈 칸도 */
    static Map<String, Object> nest(Map<String, String> flat, boolean all) {
        Map<String, Object> out = new LinkedHashMap<>();
        for (String pf : AppVersions.PLATFORMS) {
            Map<String, String> m = new LinkedHashMap<>();
            for (String f : AppVersions.FIELDS) {
                String v = flat.get(pf + "." + f);
                if (v != null || all) {
                    m.put(f, v == null ? "" : v);
                }
            }
            out.put(pf, m);
        }
        return out;
    }

    private static ResponseEntity<Map<String, Object>> err(String why) {
        return ResponseEntity.status(HttpStatus.BAD_REQUEST).body(Map.of("error", why));
    }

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
