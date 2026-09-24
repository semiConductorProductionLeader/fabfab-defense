package com.fabdefense.server.game;

/** 재접속 마감 같은 지연 작업 (구현사항 27 §3). 실제는 ws/ExecutorTimers, 테스트는 손으로 돌리는 가짜. */
public interface Timers {
    /** 걸어 둔 작업 취소. 이미 돌았으면 아무것도 안 한다 */
    interface Handle {
        void cancel();
    }

    Handle schedule(Runnable task, long delayMs);
}
