package com.fabdefense.server.ads;

import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** AdMob 서버 측 확인 설정 (구현사항 264 §7-5) */
@ConfigurationProperties("ads")
public record AdsProperties(
        /** off | log | enforce (기본 log — 옛 앱 호환) */
        @DefaultValue("log") String ssvMode,
        /** 받는 광고 단위 id (쉼표). 비면 기록 방식에서는 모두 받는다. enforce에는 꼭 있어야 한다 */
        @DefaultValue("") String ssvAdUnits,
        /** 구글 SSV 공개 키 */
        @DefaultValue("https://www.gstatic.com/admob/reward/verifier-keys.json") String ssvKeysUrl,
        /** 이보다 오래된 ad_views 줄을 매일 지운다 */
        @DefaultValue("30") int retentionDays) {

    public enum Mode { OFF, LOG, ENFORCE }

    public static AdsProperties defaults() {
        return new AdsProperties("log", "", "https://www.gstatic.com/admob/reward/verifier-keys.json", 30);
    }

    /** 모르는 값이면 시작하지 않는다 */
    public Mode mode() {
        String m = ssvMode == null ? "" : ssvMode.strip().toLowerCase(Locale.ROOT);
        return switch (m) {
            case "off" -> Mode.OFF;
            case "log", "" -> Mode.LOG;
            case "enforce" -> Mode.ENFORCE;
            default -> throw new IllegalStateException("ads.ssv-mode는 off·log·enforce 중 하나: " + ssvMode);
        };
    }

    public List<String> adUnits() {
        if (ssvAdUnits == null || ssvAdUnits.isBlank()) {
            return List.of();
        }
        return Arrays.stream(ssvAdUnits.split(",")).map(String::strip).filter(s -> !s.isEmpty()).toList();
    }

    /** 이 광고 단위의 콜백을 받나 (목록이 비면 모두) */
    public boolean allowsUnit(String adUnit) {
        List<String> u = adUnits();
        return u.isEmpty() || (adUnit != null && u.contains(adUnit));
    }

    /** enforce인데 광고 단위 목록이 비면 시작하지 않는다 (다른 앱의 콜백으로 nonce를 만들 수 있다) */
    public void check() {
        if (mode() == Mode.ENFORCE && adUnits().isEmpty()) {
            throw new IllegalStateException("ads.ssv-mode=enforce에는 ADS_SSV_AD_UNITS(출시 광고 단위 id)가 필요하다");
        }
    }
}
