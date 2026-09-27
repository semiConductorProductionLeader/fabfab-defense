package com.fabdefense.server.ws;

import com.fabdefense.server.auth.AuthProperties;
import com.fabdefense.server.auth.OidcVerifier;
import com.fabdefense.server.auth.SocialLogin;
import com.fabdefense.server.econ.EconProperties;
import com.fabdefense.server.econ.Economy;
import com.fabdefense.server.econ.FakeReceiptVerifier;
import com.fabdefense.server.econ.GodotReplayVerifier;
import com.fabdefense.server.econ.MetaData;
import com.fabdefense.server.game.AccountStore;
import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.GameProperties;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.store.JdbcAccountStore;
import javax.sql.DataSource;
import tools.jackson.databind.json.JsonMapper;
import java.nio.file.Path;
import java.security.SecureRandom;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.socket.config.annotation.EnableWebSocket;
import org.springframework.web.socket.config.annotation.WebSocketConfigurer;
import org.springframework.web.socket.config.annotation.WebSocketHandlerRegistry;
import org.springframework.web.socket.server.standard.ServletServerContainerFactoryBean;

/** WebSocket /ws 하나 (구현사항 25 §2). */
@Configuration
@EnableWebSocket
public class WsConfig implements WebSocketConfigurer {
    /** 재접속 스냅샷(녹화 전체)이 가장 크다 (27 §3). 받기 버퍼보다 크면 조각으로 받아 잇는다 (209) */
    public static final int MAX_MESSAGE_BYTES = 1024 * 1024;
    /** 받기 버퍼 — Tomcat이 연결마다 미리 잡는다 (글자 수, char라 ×2바이트). 평소 메시지·녹화 대부분이 한 번에 들어가는 크기 (209 §2) */
    public static final int RECEIVE_BUFFER_BYTES = 64 * 1024;

    private final GameProperties props;
    private final EconProperties econ;
    private final DataSource dataSource;
    private final AuthProperties auth;

    public WsConfig(GameProperties props, EconProperties econ, DataSource dataSource, AuthProperties auth) {
        this.props = props;
        this.econ = econ;
        this.dataSource = dataSource;
        this.auth = auth;
    }

    @Bean(destroyMethod = "close")
    public ExecutorTimers timers() {
        return new ExecutorTimers();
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
        // 대기열에 한도를 둔다: 넘치면 execute가 RejectedExecutionException → VERIFY_UNAVAILABLE (최종 리뷰 I3)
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
        return new Economy(accountStore(), metaData(), new SecureRandom(),
                System::currentTimeMillis,
                GodotReplayVerifier.fromConfig(econ.godotBin(), Path.of(econ.clientDir()), econ.verifyTimeoutMs()),
                new FakeReceiptVerifier(econ.fakeReceipts()), verifyExecutor(), econ);
    }

    /** 구글·애플 로그인 연결 (181) */
    @Bean
    public SocialLogin socialLogin() {
        return new SocialLogin(accounts(), accountStore(), OidcVerifier.fromProperties(auth), new SecureRandom(),
                System::currentTimeMillis);
    }

    @Bean
    public Lobby lobby() {
        return new Lobby(props, new SecureRandom(), timers(), accounts(), economy(), socialLogin());
    }

    @Bean
    public GameSocketHandler gameSocketHandler() {
        return new GameSocketHandler(lobby(), JsonMapper.builder().build(), timers(), props.rttPingMs());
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
        registry.addHandler(gameSocketHandler(), "/ws").setAllowedOriginPatterns("*");
    }
}
