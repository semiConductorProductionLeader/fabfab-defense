package com.fabdefense.server.game;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 서버 설정 (구현사항 25 §2, 27 §3). 입력 지연은 클라이언트 rules.input_delay_turns,
 * 재접속 대기는 rules.reconnect_wait_ms와 같은 값.
 */
@ConfigurationProperties("game")
public record GameProperties(
        @DefaultValue("3") int inputDelayTurns,
        @DefaultValue("15000") long idleTimeoutMs,
        @DefaultValue("60000") long reconnectWaitMs) {
}
