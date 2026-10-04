package com.fabdefense.server.appver;

import com.fabdefense.server.game.Lobby;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** 앱 버전 정책 연결 (구현사항 291 §4): 표·정책 빈을 만들고 로비 welcome에 건다 */
@Configuration
public class AppVersionConfig {
    private static final Logger log = LoggerFactory.getLogger(AppVersionConfig.class);

    @Bean
    public AppVersions appVersions(AppVersionProperties props, DataSource dataSource, Lobby lobby) {
        AppVersions v = new AppVersions(props, new AppVersionStore(dataSource), () -> System.nanoTime() / 1_000_000);
        lobby.setAppVersions(v);
        log.info("앱 버전 정책: {} (환경 {}, DB {}초마다)", v.forClient(), v.view().env(), props.refreshMs() / 1000);
        return v;
    }
}
