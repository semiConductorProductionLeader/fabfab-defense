package com.fabdefense.server.admin;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 운영자 페이지에 보일 한국어 이름 (구현사항 258 §3-5): 클라이언트 글자 파일 assets/i18n/strings.csv의 ko 칸.
 * 파일이 없거나 키가 없으면 id를 그대로 쓴다.
 */
public final class AdminNames {
    private final Map<String, String> ko;

    AdminNames(Map<String, String> ko) {
        this.ko = Map.copyOf(ko);
    }

    public static AdminNames load(Path csv) {
        Map<String, String> m = new HashMap<>();
        try {
            if (Files.isRegularFile(csv)) {
                List<String> lines = Files.readAllLines(csv, StandardCharsets.UTF_8);
                for (int i = 1; i < lines.size(); i++) {
                    List<String> cells = cells(lines.get(i));
                    if (cells.size() >= 2 && !cells.get(0).isEmpty()) {
                        m.put(cells.get(0), cells.get(1));
                    }
                }
            }
        } catch (IOException | RuntimeException e) {
            // 이름은 보기 좋으라고만 쓴다 — 못 읽으면 id
            m.clear();
        }
        return new AdminNames(m);
    }

    /** 키의 ko 글, 없으면 fallback */
    public String ko(String key, String fallback) {
        String v = ko.get(key);
        return v == null || v.isBlank() ? fallback : v;
    }

    /** CSV 한 줄 (따옴표 칸·"" 벗김). 여러 줄 칸은 이 파일에 없다 */
    static List<String> cells(String line) {
        List<String> out = new ArrayList<>();
        StringBuilder cur = new StringBuilder();
        boolean quoted = false;
        for (int i = 0; i < line.length(); i++) {
            char c = line.charAt(i);
            if (quoted) {
                if (c == '"' && i + 1 < line.length() && line.charAt(i + 1) == '"') {
                    cur.append('"');
                    i++;
                } else if (c == '"') {
                    quoted = false;
                } else {
                    cur.append(c);
                }
            } else if (c == '"') {
                quoted = true;
            } else if (c == ',') {
                out.add(cur.toString());
                cur.setLength(0);
            } else {
                cur.append(c);
            }
        }
        out.add(cur.toString());
        return out;
    }
}
