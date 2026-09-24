package com.fabdefense.server.game;

import java.util.List;

/** 테스트용 GameProperties (application.yml 기본값과 같다). */
public final class TestProps {
    public static GameProperties props() {
        return new GameProperties(3, 15000, 60000, 10, 2000, 3, 86_400_000L, List.of(5, 15, 60));
    }

    private TestProps() {
    }
}
