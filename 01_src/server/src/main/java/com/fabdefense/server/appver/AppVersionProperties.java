package com.fabdefense.server.appver;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.ConstructorBinding;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 앱 버전 정책 처음 값 (구현사항 291 §4-1). 환경 변수 APP_MIN_VERSION_IOS·APP_LATEST_VERSION_IOS·APP_MIN_VERSION_ANDROID·
 * APP_LATEST_VERSION_ANDROID. 빈 값 = 그 칸은 정책 없음. 운영자 페이지에서 바꾼 DB 값이 이긴다 (§4-2).
 * refreshMs: 노드가 DB 값을 다시 읽는 간격.
 */
@ConfigurationProperties("app-version")
public record AppVersionProperties(String minIos, String latestIos, String minAndroid, String latestAndroid,
        long refreshMs) {
    @ConstructorBinding
    public AppVersionProperties(@DefaultValue("") String minIos, @DefaultValue("") String latestIos,
            @DefaultValue("") String minAndroid, @DefaultValue("") String latestAndroid,
            @DefaultValue("30000") long refreshMs) {
        this.minIos = minIos == null ? "" : minIos.strip();
        this.latestIos = latestIos == null ? "" : latestIos.strip();
        this.minAndroid = minAndroid == null ? "" : minAndroid.strip();
        this.latestAndroid = latestAndroid == null ? "" : latestAndroid.strip();
        this.refreshMs = refreshMs;
    }

    /** 정책 없음 (테스트) */
    public static AppVersionProperties none() {
        return new AppVersionProperties("", "", "", "", 30000);
    }
}
