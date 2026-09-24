package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 협동 판의 자리별 입력 기록 (37 §4). Match가 릴레이할 때 넣고, 판 결과 검사가 읽는다.
 * 빈 입력은 넣지 않고 같은 턴은 처음 것만 (클라이언트 Recording.add와 같다).
 * 끊김 구간: 자리가 끊긴 때 그 자리가 보낸 마지막 턴부터(여유를 두고) 다시 보낸 첫 턴까지(여유를 두고).
 * 이 구간 밖에서는 그 자리 입력을 빼거나 그 자리를 대상으로 한 시스템 명령을 넣을 수 없다.
 */
public final class MatchLog {
    public static final int SEATS = 2;
    public static final int MAX_ROWS = 200_000;
    /** 끊김 구간 앞뒤 여유 턴: 입력 지연 최대(game.max-input-delay-turns 10)의 세 배 */
    public static final int DROP_SLACK_TURNS = 30;

    /** 끊김 구간 [from, to) (끝나지 않았으면 to = Integer.MAX_VALUE) */
    public record Window(int from, int to) {
        public boolean contains(int turn) {
            return turn >= from && turn < to;
        }
    }

    /** 검사용 사본 */
    public record View(List<Map<Integer, List<Integer>>> turns, boolean[] dropped, boolean[] left,
            boolean overflow, List<List<Window>> windows) {
        /** 그 자리가 이 턴에 끊겨 있었을 수 있다 */
        public boolean droppedAt(int seat, int turn) {
            for (Window w : windows.get(seat)) {
                if (w.contains(turn)) {
                    return true;
                }
            }
            return false;
        }
    }

    @SuppressWarnings("unchecked")
    private final Map<Integer, List<Integer>>[] turns = new Map[] {new HashMap<>(), new HashMap<>()};
    private final boolean[] dropped = new boolean[SEATS];
    private final boolean[] left = new boolean[SEATS];
    private boolean overflow;
    /** 자리가 보낸 가장 큰 턴 (빈 입력 포함, 없으면 −1) */
    private final int[] lastTurn = {-1, -1};
    /** 열린 끊김 구간의 시작 (없으면 −1) */
    private final int[] openFrom = {-1, -1};
    @SuppressWarnings("unchecked")
    private final List<Window>[] windows = new List[] {new ArrayList<>(), new ArrayList<>()};

    public synchronized void add(int seat, int turn, List<Integer> cmds) {
        if (openFrom[seat] >= 0) {
            // 돌아와 다시 보낸다: 끊김 구간을 닫는다
            windows[seat].add(new Window(openFrom[seat], turn + DROP_SLACK_TURNS));
            openFrom[seat] = -1;
        }
        lastTurn[seat] = Math.max(lastTurn[seat], turn);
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
        if (openFrom[seat] < 0) {
            openFrom[seat] = Math.max(0, lastTurn[seat] + 1 - DROP_SLACK_TURNS);
        }
    }

    /** 판 나가기 (19 §4: 보상 없음) */
    public synchronized void left(int seat) {
        left[seat] = true;
        dropped(seat);
    }

    public synchronized boolean isLeft(int seat) {
        return left[seat];
    }

    public synchronized View view() {
        List<List<Window>> ws = new ArrayList<>();
        for (int s = 0; s < SEATS; s++) {
            List<Window> w = new ArrayList<>(windows[s]);
            if (openFrom[s] >= 0) {
                w.add(new Window(openFrom[s], Integer.MAX_VALUE));
            }
            ws.add(List.copyOf(w));
        }
        return new View(List.of(Map.copyOf(turns[0]), Map.copyOf(turns[1])), dropped.clone(), left.clone(),
                overflow, List.copyOf(ws));
    }
}
