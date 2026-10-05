package com.fabdefense.server.admin;

import org.apache.catalina.connector.Connector;
import org.apache.coyote.AbstractProtocol;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.tomcat.servlet.TomcatServletWebServerFactory;
import org.springframework.boot.web.server.WebServerFactoryCustomizer;
import org.springframework.core.Ordered;
import org.springframework.stereotype.Component;

/**
 * 관리 포트 (구현사항 258 §3-1): admin.port > 0이면 Tomcat 커넥터를 하나 더 연다 (같은 앱, 포트로만 가른다).
 * 이 포트는 /admin/**만 받는다 (AdminPortFilter). server.port와 같으면 시작하지 않는다.
 * 토큰이 비거나 32자보다 짧으면 이 포트만 열지 않는다 (305 §6) — 서버·루프백 관리 요청(드레인)은 그대로.
 * server.port를 넣는 기본 설정보다 뒤에 돈다 (같은지 보려고).
 */
@Component
public class AdminConnectorConfig implements WebServerFactoryCustomizer<TomcatServletWebServerFactory>, Ordered {
    private static final Logger log = LoggerFactory.getLogger(AdminConnectorConfig.class);

    private final AdminProperties props;

    public AdminConnectorConfig(AdminProperties props) {
        this.props = props;
    }

    @Override
    public void customize(TomcatServletWebServerFactory factory) {
        Connector c = connector(props.port(), factory.getPort(), props.token());
        if (c != null) {
            factory.addAdditionalConnectors(c);
            log.info("관리 포트: {} (/admin/**만)", props.port());
        }
    }

    /** 관리 포트를 여는 토큰 최소 길이 (305 §6) */
    static final int MIN_TOKEN = 32;

    /** 더할 커넥터, 끔이면 null. 틀린 설정이면 예외. 토큰 값은 찍지 않는다 (길이만) */
    static Connector connector(int adminPort, int serverPort, String token) {
        if (adminPort == 0) {
            return null;
        }
        if (adminPort < 0 || adminPort > 65535) {
            throw new IllegalStateException("admin.port must be 0..65535: " + adminPort);
        }
        if (adminPort == serverPort) {
            throw new IllegalStateException("admin.port must differ from server.port: " + adminPort);
        }
        int len = token == null ? 0 : token.length();
        if (len == 0) {
            log.warn("관리 포트 끔: ADMIN_TOKEN이 없다 (관리 요청 모두 404)");
            return null;
        }
        if (len < MIN_TOKEN) {
            log.error("관리 포트 끔: ADMIN_TOKEN이 {}자 — {}자 이상이어야 한다 (openssl rand -hex 24)", len, MIN_TOKEN);
            return null;
        }
        Connector c = new Connector(TomcatServletWebServerFactory.DEFAULT_PROTOCOL);
        c.setPort(adminPort);
        // 운영자 한 명 — 스레드를 적게 (기본 200은 작은 노드에 과하다, 최종 리뷰)
        if (c.getProtocolHandler() instanceof AbstractProtocol<?> p) {
            p.setMaxThreads(4);
            p.setMinSpareThreads(1);
        }
        return c;
    }

    @Override
    public int getOrder() {
        return Ordered.LOWEST_PRECEDENCE;
    }
}
