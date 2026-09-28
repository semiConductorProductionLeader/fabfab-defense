package com.fabdefense.server.game;

import java.util.ArrayList;
import java.util.List;

/** 테스트용 타이머: 손으로 fireAll()을 불러야 돈다. */
public class FakeTimers implements Timers {
    private static final class Task {
        final Runnable run;
        final long delayMs;
        volatile boolean cancelled;

        Task(Runnable run, long delayMs) {
            this.run = run;
            this.delayMs = delayMs;
        }
    }

    private final List<Task> tasks = new ArrayList<>();

    @Override
    public synchronized Handle schedule(Runnable r, long delayMs) {
        Task t = new Task(r, delayMs);
        tasks.add(t);
        return () -> t.cancelled = true;
    }

    /** 걸려 있는 타이머를 모두 (취소된 것 빼고) 돌린다. 돌리는 중에 새로 걸린 것은 다음 번에. */
    void fireAll() {
        List<Task> now;
        synchronized (this) {
            now = new ArrayList<>(tasks);
            tasks.clear();
        }
        for (Task t : now) {
            if (!t.cancelled) {
                t.run.run();
            }
        }
    }

    synchronized int live() {
        return (int) tasks.stream().filter(t -> !t.cancelled).count();
    }

    synchronized long lastDelay() {
        return tasks.isEmpty() ? -1 : tasks.get(tasks.size() - 1).delayMs;
    }
}
