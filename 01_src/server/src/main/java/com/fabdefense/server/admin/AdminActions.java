package com.fabdefense.server.admin;

import jakarta.servlet.http.HttpServletRequest;
import java.util.ArrayList;
import java.util.List;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 운영자 동작 기록에 남길 이름·대상·요약 (구현사항 305 §3-2). 컨트롤러는 요청 속성에 적기만 하고, 표에 쓰는 것은
 * AdminActionInterceptor 한 곳이다. 여러 번 부르면 마지막 값. 토큰·몸 전체는 넣지 않는다.
 */
public final class AdminActions {
    static final String ACTION = AdminActions.class.getName() + ".action";
    static final String TARGET = AdminActions.class.getName() + ".target";
    static final String DETAIL = AdminActions.class.getName() + ".detail";

    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private AdminActions() {
    }

    public static void note(HttpServletRequest req, String action, String target, String detail) {
        req.setAttribute(ACTION, action);
        req.setAttribute(TARGET, target == null ? "" : target);
        req.setAttribute(DETAIL, detail == null ? "" : detail);
    }

    static String attr(HttpServletRequest req, String name) {
        Object v = req.getAttribute(name);
        return v instanceof String s ? s : null;
    }

    /** 정리된 항목 JSON(MailAdmin.parseItems)을 짧은 글로: "gold×5, cards g4×3, box rare, relic_shards×2(cleanroom_filter)" */
    static String items(String json) {
        try {
            List<String> out = new ArrayList<>();
            for (JsonNode it : JSON.readTree(json)) {
                String kind = it.path("kind").asString("");
                out.add(switch (kind) {
                    case "cards" -> "cards g" + it.path("grade").asInt() + "×" + it.path("count").asLong();
                    case "box" -> "box " + it.path("id").asString("");
                    default -> kind + "×" + it.path("min").asLong()
                            + (it.has("facility_id") ? "(" + it.get("facility_id").asString("") + ")" : "");
                });
            }
            return String.join(", ", out);
        } catch (RuntimeException e) {
            return "?";
        }
    }

    /** 언어별 글 JSON({"ko": …})의 ko 글 */
    static String ko(String json) {
        try {
            return JSON.readTree(json).path("ko").asString("");
        } catch (RuntimeException e) {
            return "";
        }
    }
}
