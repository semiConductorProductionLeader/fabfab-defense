package com.fabdefense.server.econ;

import com.fabdefense.server.auth.AuthProperties;
import java.nio.file.Path;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;

/**
 * 보상 무결성 보강 연결 (구현사항 289): 서버 판 버전(§1)·설정(§14)·구글 결제 서버 확인(§7)을 Economy 빈에 걸고,
 * prod에서 가짜 로그인 토큰을 켜면 시작하지 않는다(§12). WsConfig는 다른 작업이 고치는 파일이라 AdsConfig처럼 따로 둔다.
 */
@Configuration
public class IntegrityConfig {
    private static final Logger log = LoggerFactory.getLogger(IntegrityConfig.class);
    /** 구글 확인 대기열: 넘치면 버린다 (구글은 3일 안에만 확인하면 되고, 앱도 확인·consume한다) */
    static final int ACK_QUEUE = 1000;

    /** Economy에 건 것들 (서버 판 버전·구글 확인 스레드). 끌 때 스레드를 멈춘다 */
    public record Applied(String serverVersion, ExecutorService ackExecutor) implements AutoCloseable {
        @Override
        public void close() {
            ackExecutor.shutdownNow();
        }
    }

    @Bean(destroyMethod = "close")
    public Applied integrityApplied(Economy economy, EconProperties econ, IntegrityProperties integrity,
            AuthProperties auth, Environment env, GoogleReceiptVerifier google) {
        boolean prod = env.acceptsProfiles(Profiles.of("prod"));
        checkFakeTokens(prod, auth.fakeTokens());
        checkVersions(prod, integrity.checkVersions());
        // 데이터 파일이 없으면 시작하지 않는다 (조용히 버전 검사를 끄지 않게)
        String version = DataHash.version(Path.of(econ.dataDir()));
        ExecutorService googleAckExecutor = new ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS,
                new ArrayBlockingQueue<>(ACK_QUEUE), r -> {
                    Thread t = new Thread(r, "google-ack");
                    t.setDaemon(true);
                    return t;
                });
        if (integrity.checkVersions()) {
            economy.setServerVersion(version);
        } else {
            log.warn("보상 무결성: 판 버전 검사 꺼짐 (econ.integrity.check-versions=false — 개발·테스트만)");
        }
        economy.setIntegrity(integrity);
        if (google.ready()) {
            economy.setGoogleAck((storeId, token) -> {
                try {
                    googleAckExecutor.execute(() -> {
                        if (google.acknowledge(storeId, token)) {
                            log.info("google purchase acknowledged: {}", storeId);
                        }
                    });
                } catch (RejectedExecutionException e) {
                    log.warn("google acknowledge queue full, skipped {}", storeId);
                }
            });
        }
        for (String v : integrity.acceptedVersions()) {
            if (!acceptedVersionLooksRight(v)) {
                log.warn("ECON_ACCEPTED_VERSIONS: '{}' 는 판 버전 모양(p<앞머리 ≤ {}>-<해시>)이 아니다", v, Economy.PROTOCOL);
            }
        }
        log.info("보상 무결성: 받는 이전 앱 판 버전 {} (289 §1-2, 배포 README)", integrity.acceptedVersions());
        log.info("보상 무결성: 서버 판 버전 {}, 보류 하루 {}·표본 바닥 {}·새 계정 혼자 표본 {}, 결제 {}/분, 샌드박스 하루 {} (허용 계정 {}), "
                + "구글 서버 확인 {}", version, integrity.maxHeldPerDay(), integrity.minSample(),
                integrity.untrustedSample(), integrity.purchasePerMinute(), integrity.sandboxDailyLimit(),
                integrity.sandboxAccounts().size(), google.ready() ? "켬" : "끔 (서비스 계정 없음)");
        return new Applied(version, googleAckExecutor);
    }

    /**
     * 받는 이전 앱 판 버전 모양이 맞나: p&lt;n&gt;-&lt;해시&gt;, n ≤ 지금 PROTOCOL. PROTOCOL을 올리는 출시에는 옛 앞머리 앱 버전을
     * 넣는 것이 정상이다 (345 §6, 배포 README §10 (2)) — 그때 경고하지 않는다
     */
    public static boolean acceptedVersionLooksRight(String v) {
        int p = Economy.protocolOf(v);
        return p >= 0 && p <= Economy.PROTOCOL && DataSets.VERSION.matcher(v).matches();
    }

    /** 운영(prod)에서 판 버전 검사 끄기 금지 (289 §1) */
    public static void checkVersions(boolean prod, boolean checkVersions) {
        if (prod && !checkVersions) {
            throw new IllegalStateException("prod 설정에서 econ.integrity.check-versions=false 는 쓸 수 없다");
        }
    }

    /** 운영(prod)에서 가짜 로그인 토큰 금지 (289 §12, 가짜 영수증 215 §6-6과 같게) */
    public static void checkFakeTokens(boolean prod, boolean fakeTokens) {
        if (prod && fakeTokens) {
            throw new IllegalStateException("prod 설정에서 auth.fake-tokens=true 는 쓸 수 없다 (가짜 토큰으로 남의 계정에 붙게 된다)");
        }
    }
}
