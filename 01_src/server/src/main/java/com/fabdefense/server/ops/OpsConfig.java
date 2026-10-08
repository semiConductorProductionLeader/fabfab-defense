package com.fabdefense.server.ops;

import com.fabdefense.server.ads.AdsProperties;
import com.fabdefense.server.econ.EconProperties;
import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.game.ClusterProperties;
import com.fabdefense.server.telemetry.PlayStats;
import java.lang.management.ManagementFactory;
import javax.sql.DataSource;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** 운영 슬랙 알림 연결 (구현사항 315): 알림기·아침 요약 빈, Economy 결제·환불 갈고리. 웹훅이 비면 모두 꺼진 채 */
@Configuration
public class OpsConfig {
    private static final Logger log = LoggerFactory.getLogger(OpsConfig.class);

    @Bean(destroyMethod = "close")
    public SlackNotifier slackNotifier(OpsSlackProperties props, Economy economy, MetaData data) {
        SlackNotifier n = SlackNotifier.fromProperties(props);
        if (!n.enabled()) {
            log.info("운영 슬랙 알림: 끔 (SLACK_WEBHOOK_URL 없음)");
            return n;
        }
        economy.onPurchase(e -> {
            if (!OpsMessages.testEnv(e.env())) { // 샌드박스·구글 테스트·가짜는 보내지 않는다 (요약에만)
                n.sendSales(OpsMessages.purchase(e.account(), e.product(), e.env(), e.txKey(), data));
            }
        });
        economy.onRefund(e -> n.sendSales(OpsMessages.refund(e.account(), e.product(), e.reason(), e.txKey(), e.deleted(),
                e.restored())));
        log.info("운영 슬랙 알림: 켬 (결제·환불{}, 요약 {}:00 {})", n.salesSeparate() ? "은 따로 SALES 웹훅" : "",
                String.format("%02d", props.digestHour()), props.digestZone());
        return n;
    }

    @Bean(destroyMethod = "close")
    public OpsDigest opsDigest(OpsSlackProperties props, SlackNotifier notifier, DataSource ds, MetaData data,
            EconProperties econ, ClusterProperties cluster, AdsProperties ads) {
        PlayStats stats = new PlayStats(ds, System::currentTimeMillis, econ.adDayOffsetMinutes());
        OpsDigest d = new OpsDigest(props, ds, stats, data, notifier, System::currentTimeMillis,
                () -> ManagementFactory.getRuntimeMXBean().getUptime(), cluster.nodeId(),
                ads.mode() == AdsProperties.Mode.OFF);
        if (notifier.enabled()) {
            d.start();
        }
        return d;
    }
}
