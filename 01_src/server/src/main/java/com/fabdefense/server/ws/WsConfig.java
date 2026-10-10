package com.fabdefense.server.ws;

import com.fabdefense.server.auth.AppleTokens;
import com.fabdefense.server.auth.AuthProperties;
import com.fabdefense.server.auth.OidcVerifier;
import com.fabdefense.server.auth.SocialLogin;
import com.fabdefense.server.econ.AuditProperties;
import com.fabdefense.server.econ.EconProperties;
import com.fabdefense.server.econ.ReplayAuditor;
import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.AppleReceiptVerifier;
import com.fabdefense.server.econ.FakeReceiptVerifier;
import com.fabdefense.server.econ.GoogleReceiptVerifier;
import com.fabdefense.server.econ.GoogleVoidedPoller;
import com.fabdefense.server.econ.IapProperties;
import com.fabdefense.server.econ.ReceiptVerifier;
import com.fabdefense.server.econ.StoreCatalog;
import com.fabdefense.server.econ.StoreReceiptVerifier;
import com.fabdefense.server.econ.GodotReplayVerifier;
import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.Cluster;
import com.fabdefense.server.game.ClusterProperties;
import com.fabdefense.server.game.GameProperties;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.store.JdbcAccountStore;
import com.fabdefense.server.store.JdbcClusterStore;
import com.fabdefense.server.telemetry.PlayEventStore;
import com.fabdefense.server.telemetry.PlayEvents;
import com.fabdefense.server.telemetry.TelemetryProperties;
import javax.sql.DataSource;
import tools.jackson.databind.json.JsonMapper;
import java.nio.file.Path;
import java.security.SecureRandom;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.socket.config.annotation.EnableWebSocket;
import org.springframework.web.socket.config.annotation.WebSocketConfigurer;
import org.springframework.web.socket.config.annotation.WebSocketHandlerRegistry;
import org.springframework.web.socket.server.standard.ServletServerContainerFactoryBean;

/** WebSocket /ws (구현사항 25 §2)와 노드 경로 /ws/n/<노드> (248 §4-2). */
@Configuration
@EnableWebSocket
public class WsConfig implements WebSocketConfigurer {
    /** 재접속 스냅샷(녹화 전체)이 가장 크다 (27 §3). 받기 버퍼보다 크면 조각으로 받아 잇는다 (209) */
    public static final int MAX_MESSAGE_BYTES = 1024 * 1024;
    /** 받기 버퍼 — Tomcat이 연결마다 미리 잡는다 (글자 수, char라 ×2바이트). 평소 메시지는 한 번에, 큰 것은 조각으로 (209 §2, 287 §1-1) */
    public static final int RECEIVE_BUFFER_BYTES = 8192;
    /** 믿지 않는 연결(로그인 전·판 자리 없음)의 최대 메시지 (287 §1-1) */
    public static final int SMALL_MESSAGE_CHARS = 16 * 1024;
    /** 노드 전체에서 조각으로 모으는 중인 글자 수 한도 (287 §1-1) */
    public static final long ASSEMBLY_BUDGET_CHARS = 32L * 1024 * 1024;

    private static final Logger log = LoggerFactory.getLogger(WsConfig.class);

    private final GameProperties props;
    private final EconProperties econ;
    private final DataSource dataSource;
    private final AuthProperties auth;
    private final IapProperties iap;
    private final Environment env;
    private final AuditProperties audit;
    private final ClusterProperties cluster;
    private final TelemetryProperties telemetry;

    public WsConfig(GameProperties props, EconProperties econ, DataSource dataSource, AuthProperties auth,
            IapProperties iap, Environment env, AuditProperties audit, ClusterProperties cluster,
            TelemetryProperties telemetry) {
        this.telemetry = telemetry;
        this.cluster = cluster;
        this.audit = audit;
        this.props = props;
        this.econ = econ;
        this.dataSource = dataSource;
        this.auth = auth;
        this.iap = iap;
        this.env = env;
    }

    @Bean(destroyMethod = "close")
    public ExecutorTimers timers() {
        return new ExecutorTimers();
    }

    /** 연결마다 ping·hello 시한 (321 §2-4): 판 타이머와 따로, 일은 가상 스레드에서 */
    @Bean(destroyMethod = "close")
    public ExecutorTimers socketTimers() {
        return ExecutorTimers.offloading("socket-timers");
    }

    @Bean
    public AccountStore accountStore() {
        return new JdbcAccountStore(dataSource);
    }

    @Bean
    public Accounts accounts() {
        return new Accounts(accountStore(), new SecureRandom(), System::currentTimeMillis, props);
    }

    /** 재생 검증 스레드 (37 §5): verify-threads개, 데몬 */
    @Bean(destroyMethod = "shutdownNow")
    public ExecutorService verifyExecutor() {
        // 대기열에 한도를 둔다: 넘치면 execute가 RejectedExecutionException → 뒤 재생 줄은 다음 번에 (224 §4-2)
        return new ThreadPoolExecutor(econ.verifyThreads(), econ.verifyThreads(), 0L, TimeUnit.MILLISECONDS,
                new ArrayBlockingQueue<>(econ.verifyQueue()), r -> {
                    Thread t = new Thread(r, "replay-verify");
                    t.setDaemon(true);
                    return t;
                });
    }

    /** 메타 데이터 (경제·운영자 우편 검사가 같이 쓴다, 179 §3) */
    @Bean
    public MetaData metaData() {
        return MetaData.load(Path.of(econ.dataDir()));
    }

    @Bean
    public Economy economy() {
        Economy e = new Economy(accountStore(), metaData(), new SecureRandom(),
                System::currentTimeMillis,
                GodotReplayVerifier.fromConfig(econ.godotBin(), Path.of(econ.clientDir()), econ.verifyTimeoutMs()),
                receiptVerifier(), verifyExecutor(), econ, audit);
        e.setRefundReviewThreshold(iap.refundReviewThreshold());
        if (cluster.enabled()) {
            e.setNode(cluster.nodeId()); // 재생 줄은 판을 연 노드가 먼저 집는다 (248 §11-1)
        }
        return e;
    }

    /** 판 보상 뒤 재생 일꾼 (224 §4-2) */
    @Bean(destroyMethod = "close")
    public ReplayAuditor replayAuditor() {
        return new ReplayAuditor(economy(), audit.pollMs());
    }

    /**
     * 결제 영수증 검증 (215 §6): 가짜(개발만)·애플 JWS·구글 Publisher API를 앞머리로 나눈다.
     * 운영(prod) 설정에서 가짜 영수증이 켜져 있으면 시작하지 않는다 (§6-6).
     */
    @Bean
    public ReceiptVerifier receiptVerifier() {
        checkFakeReceipts(env.acceptsProfiles(Profiles.of("prod")), econ.fakeReceipts());
        GoogleReceiptVerifier google = googleReceiptVerifier();
        log.info("결제 검증: 가짜 영수증 {}, 애플 번들 {} 환경 {}, 구글 {} ({})", econ.fakeReceipts() ? "켬" : "끔",
                iap.appleBundleId(), iap.appleEnvironments(), iap.googlePackage(), google.ready() ? "준비됨" : "키 없음");
        return new StoreReceiptVerifier(new FakeReceiptVerifier(econ.fakeReceipts()), appleReceiptVerifier(), google,
                storeCatalog());
    }

    @Bean
    public StoreCatalog storeCatalog() {
        return StoreCatalog.load(Path.of(econ.dataDir()));
    }

    /** 애플 JWS 확인: 영수증과 서버 알림(246 §8)이 같이 쓴다 */
    @Bean
    public AppleReceiptVerifier appleReceiptVerifier() {
        return AppleReceiptVerifier.fromProperties(iap, storeCatalog());
    }

    /** 구글 Publisher API: 영수증 확인과 무효 구매 조회(246 §9)가 같은 서비스 계정·접근 토큰을 쓴다 */
    @Bean
    public GoogleReceiptVerifier googleReceiptVerifier() {
        return GoogleReceiptVerifier.fromProperties(iap, storeCatalog());
    }

    /** 구글 무효 구매 주기 조회 (246 §9). 키가 없거나 간격 0이면 꺼짐 */
    @Bean(destroyMethod = "close")
    public GoogleVoidedPoller googleVoidedPoller() {
        GoogleReceiptVerifier google = googleReceiptVerifier();
        GoogleVoidedPoller p = new GoogleVoidedPoller(google.ready() ? google::voidedPage : null, economy(),
                accountStore(), System::currentTimeMillis, iap.googleVoidedPollMs());
        log.info("구글 무효 구매 조회: {}", p.scheduled() ? "켬 " + iap.googleVoidedPollMs() / 60000 + "분마다"
                : google.ready() ? "끔 (간격 0)" : "끔 (서비스 계정 없음)");
        return p;
    }

    /** 운영에서 가짜 영수증 금지 (215 §6-6) */
    public static void checkFakeReceipts(boolean prod, boolean fakeReceipts) {
        if (prod && fakeReceipts) {
            throw new IllegalStateException("prod 설정에서 econ.fake-receipts=true 는 쓸 수 없다 (가짜 결제로 다이아를 받게 된다)");
        }
    }

    /** 애플 토큰 교환·폐기 (244 §4-3). 키가 없으면 꺼진 채로 (시작 로그 한 번) */
    @Bean(destroyMethod = "close")
    public AppleTokens appleTokens() {
        return AppleTokens.fromProperties(auth, accountStore());
    }

    /** 구글·애플 로그인 연결 (181) */
    @Bean
    public SocialLogin socialLogin() {
        return new SocialLogin(accounts(), accountStore(), OidcVerifier.fromProperties(auth), new SecureRandom(),
                System::currentTimeMillis, appleTokens());
    }

    /** 노드 이름이 있으면 여러 노드 모드: 랜덤 대기표·방 코드를 DB에 (248 §5) */
    @Bean
    public Lobby lobby() {
        Cluster cl = null;
        if (cluster.enabled()) {
            cl = new Cluster(cluster.nodeId(), new JdbcClusterStore(dataSource, cluster.staleMs()), cluster.maxHops(),
                    cluster.claimTimeoutMs(), System::currentTimeMillis);
            log.info("여러 노드 모드: 노드 {}", cluster.nodeId());
        }
        Lobby lobby = new Lobby(props, new SecureRandom(), timers(), accounts(), economy(), socialLogin(), cl);
        lobby.setTelemetry(playEvents());
        lobby.setRelayMinTurnMs(econ.minTurnMs()); // 판 결과 검사와 한 설정 (287 §3-1)
        return lobby;
    }

    /** 플레이 기록 받기 (262 §4-2): 쓰기 스레드·매일 지우기. 끌 때 남은 줄을 쓴다 */
    @Bean(destroyMethod = "close")
    public PlayEvents playEvents() {
        accountStore(); // deleted_accounts 표가 먼저 있어야 한다
        PlayEvents p = new PlayEvents(telemetry, new PlayEventStore(dataSource), System::currentTimeMillis).start();
        log.info("플레이 기록: {}", telemetry.enabled() ? "켬 (보관 " + telemetry.retentionDays() + "일)" : "끔");
        return p;
    }

    /** 여러 노드 살려 두기 (248 §5-3): sweep-ms마다. 한 대 모드는 아무것도 걸지 않는다 */
    @Bean(destroyMethod = "shutdownNow")
    public ScheduledExecutorService clusterSweeper() {
        ScheduledExecutorService s = Executors.newSingleThreadScheduledExecutor(r -> {
            Thread t = new Thread(r, "cluster-sweep");
            t.setDaemon(true);
            return t;
        });
        if (cluster.enabled()) {
            Lobby lobby = lobby();
            s.scheduleWithFixedDelay(() -> {
                try {
                    lobby.sweep();
                } catch (RuntimeException e) {
                    log.warn("cluster sweep: {}", e.toString()); // 한 번 실패해도 다음 주기는 돈다
                }
            }, cluster.sweepMs(), cluster.sweepMs(), TimeUnit.MILLISECONDS);
        }
        return s;
    }

    @Bean
    public GameSocketHandler gameSocketHandler() {
        return new GameSocketHandler(lobby(), JsonMapper.builder().build(), socketTimers(), props.rttPingMs(),
                props.helloTimeoutMs(), connectionLimiter(), ASSEMBLY_BUDGET_CHARS);
    }

    /** 동시 연결 수 (287 §1-3) */
    @Bean
    public ConnectionLimiter connectionLimiter() {
        return new ConnectionLimiter(props.maxConnectionsPerIp(), props.maxConnections());
    }

    @Bean
    public ServletServerContainerFactoryBean createWebSocketContainer() {
        ServletServerContainerFactoryBean c = new ServletServerContainerFactoryBean();
        c.setMaxTextMessageBufferSize(RECEIVE_BUFFER_BYTES);
        c.setMaxSessionIdleTimeout(props.idleTimeoutMs());
        return c;
    }

    @Override
    public void registerWebSocketHandlers(WebSocketHandlerRegistry registry) {
        registry.addHandler(gameSocketHandler(), "/ws", NodePathInterceptor.PREFIX + "*")
                .addInterceptors(new NodePathInterceptor(lobby().nodeId()), new ConnectionGate(connectionLimiter()))
                .setAllowedOriginPatterns("*");
    }
}
