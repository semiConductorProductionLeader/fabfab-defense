package com.fabdefense.server.coupon;

import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.io.InputStream;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * 웹 쿠폰 쪽 요청 POST /coupon/redeem (구현사항 280 §3-6). 몸 {account, code}, 1KB까지. 인증 없음 — 보상은 그 계정 우편함으로만 간다.
 * 답 200 {ok} / {ok:false, code}, TOO_MANY는 429. CORS는 CouponConfig.
 */
@RestController
public class CouponWebController {
    public static final String PATH = "/coupon/redeem";
    static final int MAX_BODY = 1024;
    static final Pattern ACCOUNT = Pattern.compile("[A-Za-z0-9]{1,16}");
    private static final Pattern NUMERIC = Pattern.compile("[0-9a-fA-F:.]+");
    private static final ObjectMapper JSON = JsonMapper.builder().build();

    private final Coupons coupons;
    private final CouponProperties props;

    public CouponWebController(Coupons coupons, CouponProperties props) {
        this.coupons = coupons;
        this.props = props;
    }

    @PostMapping(PATH)
    public ResponseEntity<Map<String, Object>> redeem(HttpServletRequest req) {
        if (!props.webEnabled()) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).build();
        }
        String raw;
        try {
            raw = readCapped(req);
        } catch (IOException e) {
            return bad();
        }
        if (raw == null) {
            return ResponseEntity.status(HttpStatus.CONTENT_TOO_LARGE).body(fail("BAD_REQUEST"));
        }
        JsonNode b;
        try {
            b = JSON.readTree(raw);
        } catch (RuntimeException e) {
            return bad();
        }
        if (b == null || !b.isObject() || !b.path("account").isString() || !b.path("code").isString()) {
            return bad();
        }
        // 계정 ID는 대문자·숫자 (RoomCodes.CHARS) — 소문자로 적어도 찾는다
        String account = b.get("account").asString().strip().toUpperCase(java.util.Locale.ROOT);
        String code = b.get("code").asString();
        if (!ACCOUNT.matcher(account).matches() || code.isEmpty() || code.length() > CouponCodes.MAX_RAW) {
            return bad();
        }
        CouponStore.Redeemed r = coupons.redeem(account, code, "web", clientIp(req));
        if (r.code() == CouponStore.Code.OK) {
            return ResponseEntity.ok(Map.of("ok", true));
        }
        HttpStatus st = r.code() == CouponStore.Code.TOO_MANY ? HttpStatus.TOO_MANY_REQUESTS : HttpStatus.OK;
        return ResponseEntity.status(st).body(fail(r.code().name()));
    }

    private static ResponseEntity<Map<String, Object>> bad() {
        return ResponseEntity.badRequest().body(fail("BAD_REQUEST"));
    }

    private static Map<String, Object> fail(String code) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("ok", false);
        m.put("code", code);
        return m;
    }

    /**
     * 시도 제한에 쓰는 IP (280 §3-6): 받은 주소가 루프백·사설 대역(게이트웨이·한 대 구성의 Caddy)이면 X-Forwarded-For의 마지막 값
     * (Caddy가 본 주소), 아니면 받은 주소. server.forward-headers-strategy는 끈 채로 둔다 (AdminGuard)
     */
    static String clientIp(HttpServletRequest req) {
        String remote = req.getRemoteAddr();
        if (remote == null) {
            return "?";
        }
        if (proxy(remote)) {
            String xff = req.getHeader("X-Forwarded-For");
            if (xff != null && !xff.isBlank()) {
                String last = xff.substring(xff.lastIndexOf(',') + 1).strip();
                if (!last.isEmpty() && last.length() <= 45 && NUMERIC.matcher(last).matches()) {
                    return last;
                }
            }
        }
        return remote;
    }

    private static boolean proxy(String addr) {
        if (!NUMERIC.matcher(addr).matches()) {
            return false;
        }
        try {
            InetAddress a = InetAddress.getByName(addr);
            return a.isLoopbackAddress() || a.isSiteLocalAddress();
        } catch (UnknownHostException e) {
            return false;
        }
    }

    /** 너무 크면 null */
    private static String readCapped(HttpServletRequest req) throws IOException {
        if (req.getContentLengthLong() > MAX_BODY) {
            return null;
        }
        try (InputStream in = req.getInputStream()) {
            byte[] b = in.readNBytes(MAX_BODY + 1);
            return b.length > MAX_BODY ? null : new String(b, StandardCharsets.UTF_8);
        }
    }
}
