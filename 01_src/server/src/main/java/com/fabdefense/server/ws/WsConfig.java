package com.fabdefense.server.ws;

import com.fabdefense.server.game.Accounts;
import com.fabdefense.server.game.GameProperties;
import com.fabdefense.server.game.Lobby;
import com.fabdefense.server.store.JdbcAccountStore;
import javax.sql.DataSource;
import tools.jackson.databind.json.JsonMapper;
import java.security.SecureRandom;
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
    /** 재접속 스냅샷(녹화 전체)이 가장 크다 (27 §3) */
    public static final int MAX_MESSAGE_BYTES = 1024 * 1024;

    private final GameProperties props;
    private final DataSource dataSource;

    public WsConfig(GameProperties props, DataSource dataSource) {
        this.props = props;
        this.dataSource = dataSource;
    }

    @Bean(destroyMethod = "close")
    public ExecutorTimers timers() {
        return new ExecutorTimers();
    }

    @Bean
    public Accounts accounts() {
        return new Accounts(new JdbcAccountStore(dataSource), new SecureRandom(), System::currentTimeMillis, props);
    }

    @Bean
    public Lobby lobby() {
        return new Lobby(props, new SecureRandom(), timers(), accounts());
    }

    @Bean
    public GameSocketHandler gameSocketHandler() {
        return new GameSocketHandler(lobby(), JsonMapper.builder().build(), timers(), props.rttPingMs());
    }

    @Bean
    public ServletServerContainerFactoryBean createWebSocketContainer() {
        ServletServerContainerFactoryBean c = new ServletServerContainerFactoryBean();
        c.setMaxTextMessageBufferSize(MAX_MESSAGE_BYTES);
        c.setMaxSessionIdleTimeout(props.idleTimeoutMs());
        return c;
    }

    @Override
    public void registerWebSocketHandlers(WebSocketHandlerRegistry registry) {
        registry.addHandler(gameSocketHandler(), "/ws").setAllowedOriginPatterns("*");
    }
}
