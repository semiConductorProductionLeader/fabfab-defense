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
 * 운영자 앱 버전 정책 (구현사항 291 §4-4): GET 보기, POST 바꾼 칸만 저장 (문자열 = DB 값, null = 환경 값 따르기,
 * 없는 칸 = 그대로), DELETE 모두 환경 변수로 되돌리기. 보호는 AdminGuard (258 §3-2).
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
        AdminActions.note(req, "app_version.save", "", "");
        JsonNode b = body(req);
        if (b == null) {
            return err("json");
        }
        Map<String, String> changes = new LinkedHashMap<>();
        for (Map.Entry<String, JsonNode> p : b.properties()) {
            if (!AppVersions.PLATFORMS.contains(p.getKey()) || !p.getValue().isObject()) {
                return err(p.getKey() + ": unknown platform");
            }
            for (Map.Entry<String, JsonNode> f : p.getValue().properties()) {
                String k = p.getKey() + "." + f.getKey();
                if (!AppVersions.FIELDS.contains(f.getKey())) {
                    return err(k + ": unknown field");
                }
                if (f.getValue().isNull()) {
                    changes.put(k, null);
                } else if (f.getValue().isString()) {
                    String v = f.getValue().asString().strip();
                    if (!AppVersions.valid(v)) {
                        return err(k + ": version like 1.2.3");
                    }
                    changes.put(k, v);
                } else {
                    return err(k + ": string or null required");
                }
            }
        }
        if (changes.isEmpty()) {
            return err("no changes");
        }
        AdminActions.note(req, "app_version.save", "", changesText(changes));
        try {
            versions.save(changes, nowMs.getAsLong() / 1000);
        } catch (IllegalArgumentException e) {
            return err(e.getMessage());
        }
        return ResponseEntity.ok(view());
    }

    @DeleteMapping
    public ResponseEntity<Map<String, Object>> reset(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        if (denied != null) {
            return denied;
        }
        AdminActions.note(req, "app_version.reset", "", "");
        versions.reset();
        return ResponseEntity.ok(view());
    }

    /** 운영 기록 요약 (305 §3-2): "ios.min=1.0.2, android.latest=(env)" — null은 환경 값 따르기, ""는 끔 */
    static String changesText(Map<String, String> changes) {
        StringBuilder sb = new StringBuilder();
        changes.forEach((k, v) -> {
            if (sb.length() > 0) {
                sb.append(", ");
            }
            sb.append(k).append('=').append(v == null ? "(env)" : v.isEmpty() ? "(off)" : v);
        });
        return sb.toString();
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
