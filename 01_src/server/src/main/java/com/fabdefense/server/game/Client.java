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
}
