package com.fabdefense.server.admin;

import com.fabdefense.server.econ.EconProperties;
import com.fabdefense.server.econ.MetaData;
import jakarta.servlet.http.HttpServletRequest;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;

/**
 * 운영자 우편 선택지 (구현사항 258 §3-5): 항목 종류·카드 등급·상자·설비·한도. 페이지가 서버 데이터에서 받아 오래되지 않게.
 * 보호는 AdminGuard (토큰까지).
 */
@RestController
public class AdminMailOptionsController {
    private final AdminGuard guard;
    private final Map<String, Object> options;

    @Autowired
    public AdminMailOptionsController(MetaData data, AdminProperties props, EconProperties econ) {
        this(data, props, AdminNames.load(Path.of(econ.clientDir()).resolve("assets/i18n/strings.csv")));
    }

    AdminMailOptionsController(MetaData data, AdminProperties props, AdminNames names) {
        this.guard = new AdminGuard(props);
        this.options = build(data, names);
    }

    @GetMapping("/admin/mail/options")
    public ResponseEntity<Map<String, Object>> options(HttpServletRequest req) {
        ResponseEntity<Map<String, Object>> denied = guard.deny(req);
        return denied != null ? denied : ResponseEntity.ok(options);
    }

    static Map<String, Object> build(MetaData data, AdminNames names) {
        List<Map<String, Object>> kinds = new ArrayList<>();
        for (MailAdmin.Kind k : MailAdmin.KINDS) {
            kinds.add(Map.of("kind", k.kind(), "name", k.name()));
        }
        List<Map<String, Object>> grades = new ArrayList<>();
        for (int g = 0; g <= 4; g++) {
            // MailAdmin 검사와 같다: 0~4 중 유닛이 있는 등급
            if (!data.unitsOfGrade(g).isEmpty()) {
                grades.add(Map.of("grade", g, "name", names.ko("GRADE_" + g, "등급 " + g)));
            }
        }
        List<Map<String, Object>> boxes = new ArrayList<>();
        for (JsonNode b : data.meta().path("boxes")) {
            String id = b.path("id").asString();
            boxes.add(Map.of("id", id, "name", names.ko("BOX_" + id.toUpperCase(Locale.ROOT), id)));
        }
        List<Map<String, Object>> facilities = new ArrayList<>();
        for (JsonNode f : data.facilities()) {
            String id = f.path("id").asString();
            facilities.add(Map.of("id", id, "name", names.ko("FAC_" + id.toUpperCase(Locale.ROOT), id)));
        }
        Map<String, Object> limits = new LinkedHashMap<>();
        limits.put("max_items", MailAdmin.MAX_ITEMS);
        limits.put("max_title", MailAdmin.MAX_TITLE);
        limits.put("max_body", MailAdmin.MAX_BODY);
        limits.put("max_amount", MailAdmin.MAX_AMOUNT);
        limits.put("max_days", MailAdmin.MAX_DAYS);
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("kinds", List.copyOf(kinds));
        out.put("grades", List.copyOf(grades));
        out.put("boxes", List.copyOf(boxes));
        out.put("facilities", List.copyOf(facilities));
        out.put("limits", limits);
        out.put("locales", List.of("ko", "en", "ja"));
        return java.util.Collections.unmodifiableMap(out);
    }
}
