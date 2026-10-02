package com.fabdefense.server.ads;

import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.game.AccountStore;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** AdMob SSV 연결 (구현사항 264 §7): 키·확인·표·지급 문(Economy에 건다)·매일 지우기 */
@Configuration
public class AdsConfig {
    private static final Logger log = LoggerFactory.getLogger(AdsConfig.class);
    static final long DAY_MS = 86_400_000L;

    private final AdsProperties props;
    private final DataSource dataSource;

    public AdsConfig(AdsProperties props, DataSource dataSource) {
        props.check();
        this.props = props;
        this.dataSource = dataSource;
    }

    @Bean
    public AdViewStore adViewStore(AccountStore accounts) {
        // accounts: deleted_accounts 표가 먼저 있어야 한다
        return new AdViewStore(dataSource);
    }

    @Bean
    public AdMobSsv adMobSsv() {
        return new AdMobSsv(AdMobKeys.http(props.ssvKeysUrl(), System::currentTimeMillis));
    }

    @Bean
    public AdViewGate adViewGate(AdViewStore store, Economy economy) {
        AdViewGate gate = new AdViewGate(props.mode(), store, System::currentTimeMillis);
        economy.setAdGate(gate);
        log.info("광고 확인(SSV): {} 방식, 광고 단위 {}", props.mode().name().toLowerCase(),
                props.adUnits().isEmpty() ? "모두" : props.adUnits());
        return gate;
    }

    /** 보관 기간 넘은 ad_views 줄을 매일 지운다 (264 §7-3) */
    @Bean(destroyMethod = "shutdownNow")
    public ScheduledExecutorService adViewPurger(AdViewStore store) {
        ScheduledExecutorService s = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "ad-views-purge");
            t.setDaemon(true);
            return t;
        });
        s.scheduleWithFixedDelay(() -> {
            try {
                int n = store.purgeBefore(System.currentTimeMillis() - props.retentionDays() * DAY_MS);
                if (n > 0) {
                    log.info("ad_views: {}일 넘은 줄 {}개 지움", props.retentionDays(), n);
                }
            } catch (RuntimeException e) {
                log.warn("ad_views purge: {}", e.toString());
            }
        }, 90_000L, DAY_MS, TimeUnit.MILLISECONDS);
        return s;
    }
}
