package com.fabdefense.server.game;

import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * 서버 설정 (구현사항 25 §2, 27 §3, 29 §3). 입력 지연 최소는 클라이언트 rules.input_delay_turns,
 * 재접속 대기는 rules.reconnect_wait_ms와 같은 값.
 */
@ConfigurationProperties("game")
public record GameProperties(
        @DefaultValue("3") int inputDelayTurns,
        @DefaultValue("15000") long idleTimeoutMs,
        @DefaultValue("60000") long reconnectWaitMs,
        @DefaultValue("10") int maxInputDelayTurns,
        @DefaultValue("2000") long rttPingMs,
        @DefaultValue("3") int leaveLimit,
        @DefaultValue("86400000") long leaveWindowMs,
        @DefaultValue({"5", "15", "60"}) List<Integer> leavePenaltyMinutes) {
}
