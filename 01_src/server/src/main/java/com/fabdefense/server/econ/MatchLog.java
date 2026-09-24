package com.fabdefense.server.econ;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 협동 판의 자리별 입력 기록 (37 §4). Match가 릴레이할 때 넣고, 판 결과 검사가 읽는다.
 * 빈 입력은 넣지 않고 같은 턴은 처음 것만 (클라이언트 Recording.add와 같다).
 */
public final class MatchLog {
    public static final int SEATS = 2;
    public static final int MAX_ROWS = 200_000;

    /** 검사용 사본 */
    public record View(List<Map<Integer, List<Integer>>> turns, boolean[] dropped, boolean[] left,
            boolean overflow) {
    }

    @SuppressWarnings("unchecked")
    private final Map<Integer, List<Integer>>[] turns = new Map[] {new HashMap<>(), new HashMap<>()};
    private final boolean[] dropped = new boolean[SEATS];
    private final boolean[] left = new boolean[SEATS];
    private boolean overflow;

    public synchronized void add(int seat, int turn, List<Integer> cmds) {
        if (cmds.isEmpty() || turns[seat].containsKey(turn)) {
            return;
        }
        if (turns[seat].size() >= MAX_ROWS) {
            overflow = true;
            return;
        }
        turns[seat].put(turn, List.copyOf(cmds));
    }

    /** 끊김·떠남 (27 §5: 동료가 시스템 명령을 넣고 이 자리 입력을 쓰지 않을 수 있다) */
    public synchronized void dropped(int seat) {
        dropped[seat] = true;
    }

    /** 판 나가기 (19 §4: 보상 없음) */
    public synchronized void left(int seat) {
        left[seat] = true;
        dropped[seat] = true;
    }

    public synchronized boolean isLeft(int seat) {
        return left[seat];
    }

    public synchronized View view() {
        return new View(List.of(Map.copyOf(turns[0]), Map.copyOf(turns[1])), dropped.clone(), left.clone(),
                overflow);
    }
}
