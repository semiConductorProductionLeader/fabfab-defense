package com.fabdefense.server.ads;

import jakarta.servlet.http.HttpServletRequest;
import java.util.function.LongSupplier;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * AdMob 서버 측 확인 콜백 GET /ads/admob/ssv (구현사항 264 §7-1·§7-2·§7-6). 인증 없음 — 서명이 인증.
 * 서명 틀림·키 없음 → 403. 서명이 맞으면 늘 200 (형식이 다르거나 허용하지 않는 광고 단위면 적지 않음).
 */
@RestController
public class AdMobSsvController {
    private static final Logger log = LoggerFactory.getLogger(AdMobSsvController.class);
    public static final String PATH = "/ads/admob/ssv";
    /** custom_data = "<자리>.<nonce>" (클라이언트 MetaContext.show_ad) */
    static final Pattern CUSTOM = Pattern.compile("([a-z_]{1,32})\\.([0-9a-f]{16,32})");
    static final Pattern ACCOUNT = Pattern.compile("[A-Za-z0-9]{1,16}");
    static final int MAX_QUERY = 4096;

    private final AdMobSsv ssv;
    private final AdViewStore store;
    private final AdsProperties props;
    private final LongSupplier clock;

    @Autowired
    public AdMobSsvController(AdMobSsv ssv, AdViewStore store, AdsProperties props) {
        this(ssv, store, props, System::currentTimeMillis);
    }

    AdMobSsvController(AdMobSsv ssv, AdViewStore store, AdsProperties props, LongSupplier clock) {
        this.ssv = ssv;
        this.store = store;
        this.props = props;
        this.clock = clock;
    }

    @GetMapping(PATH)
    public ResponseEntity<String> receive(HttpServletRequest req) {
        return handle(req.getQueryString());
    }

    ResponseEntity<String> handle(String query) {
        if (query == null || query.length() > MAX_QUERY) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body("signature");
        }
        AdMobSsv.Callback c = ssv.verify(query);
        if (c == null) {
            log.warn("AdMob SSV: 서명 확인 실패");
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body("signature");
        }
        if (!props.allowsUnit(c.adUnit())) {
            log.warn("AdMob SSV: 허용하지 않는 광고 단위 {} — 적지 않음", c.adUnit());
            return ResponseEntity.ok("ignored");
        }
        Matcher m = CUSTOM.matcher(c.customData());
        if (!m.matches() || !ACCOUNT.matcher(c.userId()).matches()) {
            // AdMob 콘솔 "확인 URL" 시험 콜백 등: 값이 비어 있다
            log.info("AdMob SSV: 우리 형식이 아닌 콜백 (시험?) ad_unit={}", c.adUnit());
            return ResponseEntity.ok("ok");
        }
        try {
            AdViewStore.Ssv r = store.recordSsv(m.group(2), c.userId(), m.group(1), c.transactionId(), clock.getAsLong());
            if (r == AdViewStore.Ssv.MISMATCH) {
                log.warn("AdMob SSV: nonce가 다른 계정·자리 줄과 겹침 — 적지 않음 (kind={} account={})", m.group(1),
                        c.userId());
            }
            return ResponseEntity.ok("ok");
        } catch (RuntimeException e) {
            // DB 오류: 구글이 다시 보낸다
            log.error("AdMob SSV 저장 실패", e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body("server");
        }
    }
}
