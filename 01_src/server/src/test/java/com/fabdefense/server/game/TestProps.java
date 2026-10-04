package com.fabdefense.server.game;

import java.util.List;

/** 테스트용 GameProperties (application.yml 기본값과 같다). */
public final class TestProps {
    public static GameProperties props() {
        return new GameProperties(3, 15000, 60000, 10, 2000, 3, 86_400_000L, List.of(5, 15, 60), 10000, 256, 4000, 40,
                400, 10, 60, 300, 5000);
    }

    /** 연결·요청 제한을 끈 설정 (많은 메시지를 한꺼번에 보내는 테스트) */
    public static GameProperties unlimited() {
        return new GameProperties(3, 15000, 60000, 10, 2000, 3, 86_400_000L, List.of(5, 15, 60), 10000, 0, 0, 0, 0, 0,
                0, 0, 0);
    }

    private TestProps() {
    }
}
