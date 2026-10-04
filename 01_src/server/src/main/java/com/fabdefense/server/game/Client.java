package com.fabdefense.server.game;

import java.util.Map;

/** 연결 하나. 게임 로직은 소켓을 모르고 이것만 쓴다 (테스트는 가짜 구현). */
public interface Client {
    void send(Map<String, Object> msg);

    void close();

    /** 서버가 잰 왕복 시간 ms, 모르면 −1 (29 §3) */
    default int rttMs() {
        return -1;
    }

    /** 제한 열쇠로 쓰는 사용자 IP (ClientIp.key, IPv6는 /64). 모르면 null — IP 제한을 건너뛴다 (287 §1-3) */
    default String ip() {
        return null;
    }

    /** 닫기 코드를 붙여 닫는다 (1008 정책 위반 등, 287). 소켓이 아니면 그냥 닫기 */
    default void close(int code, String reason) {
        close();
    }
}
