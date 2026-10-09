package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.BitSet;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 협동 판의 자리별 입력 기록 (37 §4, 287 §3). Match가 릴레이하기 전에 넣고(결과에 따라 나를지 정한다), 판 결과 검사가 읽는다.
 * 같은 (자리, 턴)은 처음 메시지만 — 빈 입력도 처음 것이면 그 턴의 입력이다 (클라이언트 LockstepDriver._store_input과 같다).
 * 두 번째부터는 릴레이하지 않으므로 서버 기록 = 두 기기가 실행한 입력 = 녹화.
 * 자리마다 명령 정수 MAX_INTS_PER_SEAT개까지 적고, 넘는 턴은 빈 입력으로 나른다 (TRUNCATED) — 기록과 실행이 계속 같다.
 * 끊김 구간: 자리가 끊긴 때 그 자리가 보낸 마지막 턴부터(여유를 두고) 다시 보낸 첫 턴까지(여유를 두고).
 * 이 구간 밖에서는 그 자리 입력을 빼거나 그 자리를 대상으로 한 시스템 명령을 넣을 수 없다.
 */
public final class MatchLog {
    public static final int SEATS = 2;
    /** 자리마다 적는 비지 않은 턴 수 상한 (정수 한도가 먼저 닿는다 — 한 줄 ≥ 5개) */
    public static final int MAX_ROWS = 200_000;
    /** 턴 번호 절대 상한 (녹화 검사 MAX_FINAL_TURN 216000 = 3시간 + 여유, 287 §3-1) */
    public static final int MAX_TURN = 220_000;
    /** 자리마다 적는 명령 정수 상한 (명령 2만 개 ≈ 400KB, 287 §3-3) */
    public static final int MAX_INTS_PER_SEAT = 100_000;
    /** 끊김 구간 앞뒤 여유 턴: 입력 지연 최대(game.max-input-delay-turns 10)의 세 배 */
    public static final int DROP_SLACK_TURNS = 30;
    /** 자리마다 적는 해시 수 (20턴마다 → 3시간 판이면 약 10800개) */
    public static final int MAX_HASHES = 20_000;

    /** add 결과: KEEP·EMPTY는 그대로 나르고, TRUNCATED는 빈 입력으로, REJECT는 나르지 않는다 */
    public enum Add { KEEP, EMPTY, TRUNCATED, REJECT }

    /** 끊김 구간 [from, to) (끝나지 않았으면 to = Integer.MAX_VALUE) */
    public record Window(int from, int to) {
        public boolean contains(int turn) {
            return turn >= from && turn < to;
        }
    }

    /** 검사용 사본 */
    public record View(List<Map<Integer, int[]>> turns, boolean[] dropped, boolean[] left, List<List<Window>> windows) {
        /** 그 자리가 그 턴에 보낸 명령 (기록한 비지 않은 입력), 없으면 null */
        public int[] at(int seat, int turn) {
            return turns.get(seat).get(turn);
        }

        /** 그 자리의 기록한 턴들 */
        public Iterable<Integer> turnsOf(int seat) {
            return turns.get(seat).keySet();
        }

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

    /** 자리마다 받은 턴 (빈 입력 포함) */
    private final BitSet[] seen = {new BitSet(), new BitSet()};
    @SuppressWarnings("unchecked")
    private final Map<Integer, int[]>[] turns = new Map[] {new HashMap<>(), new HashMap<>()};
    private final int[] ints = new int[SEATS];
    private final boolean[] dropped = new boolean[SEATS];
    private final boolean[] left = new boolean[SEATS];
    /** 자리가 보낸 가장 큰 턴 (빈 입력 포함, 없으면 −1) */
    private final int[] lastTurn = {-1, -1};
    /** 열린 끊김 구간의 시작 (없으면 −1) */
    private final int[] openFrom = {-1, -1};
    @SuppressWarnings("unchecked")
    private final List<Window>[] windows = new List[] {new ArrayList<>(), new ArrayList<>()};
    /** 자리마다 받은 해시 턴 (처음 것만 나른다) */
    private final BitSet[] hashSeen = {new BitSet(), new BitSet()};
    /** 자리별 해시 (224 §3-4): 턴 → 값, 턴마다 처음 것 */
    @SuppressWarnings("unchecked")
    private final Map<Integer, Long>[] hashes = new Map[] {new HashMap<>(), new HashMap<>()};
    /** 두 자리가 다 보낸 턴 중 값이 다른 턴 수 */
    private int hashMismatches;
    private int hashesCompared;

    /** 릴레이할 turn 하나. 결과대로 나른다 (Match) */
    public synchronized Add add(int seat, int turn, List<Integer> cmds) {
        if (turn < 0 || turn > MAX_TURN || seen[seat].get(turn)) {
            return Add.REJECT;
        }
        seen[seat].set(turn);
        if (openFrom[seat] >= 0) {
            // 돌아와 다시 보낸다: 끊김 구간을 닫는다
            windows[seat].add(new Window(openFrom[seat], turn + DROP_SLACK_TURNS));
            openFrom[seat] = -1;
        }
        lastTurn[seat] = Math.max(lastTurn[seat], turn);
        if (cmds.isEmpty()) {
            return Add.EMPTY;
        }
        if (ints[seat] + cmds.size() > MAX_INTS_PER_SEAT || turns[seat].size() >= MAX_ROWS) {
            return Add.TRUNCATED;
        }
        int[] a = new int[cmds.size()];
        for (int i = 0; i < a.length; i++) {
            a[i] = cmds.get(i);
        }
        turns[seat].put(turn, a);
        ints[seat] += a.length;
        return Add.KEEP;
    }

    /** 서버가 나를 hash {n, h} (224 §3-4). 같은 턴 두 번째·상한 밖이면 false (나르지 않는다) */
    public synchronized boolean hash(int seat, int turn, long h) {
        if (turn < 0 || turn > MAX_TURN || hashSeen[seat].get(turn)) {
            return false;
        }
        hashSeen[seat].set(turn);
        if (hashes[seat].size() >= MAX_HASHES) {
            return true; // 나르기는 한다 (기기끼리 어긋남 보기), 적지만 않는다
        }
        hashes[seat].put(turn, h);
        Long other = hashes[1 - seat].get(turn);
        if (other != null) {
            hashesCompared++;
            if (other != h) {
                hashMismatches++;
            }
        }
        return true;
    }

    /** 그 자리가 그 턴에 보낸 해시, 없으면 null */
    public synchronized Long hashAt(int seat, int turn) {
        return hashes[seat].get(turn);
    }

    public synchronized int hashMismatches() {
        return hashMismatches;
    }

    public synchronized int hashesCompared() {
        return hashesCompared;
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

    /**
     * 판이 끝난 뒤 DB에 두는 꼴 (317 §4-1): 자리별 턴 → 명령, dropped·left, 끊김 구간(열린 구간은 to = -1), 자리별 해시,
     * 어긋남 수. 다른 노드가 fromJson으로 되살려 결과 검사(RecordingCheck·settle)에 쓴다
     */
    public synchronized String toJson() {
        Map<String, Object> m = new java.util.LinkedHashMap<>();
        List<Map<String, int[]>> ts = new ArrayList<>();
        List<Map<String, Long>> hs = new ArrayList<>();
        List<List<int[]>> ws = new ArrayList<>();
        for (int s = 0; s < SEATS; s++) {
            Map<String, int[]> t = new java.util.TreeMap<>();
            turns[s].forEach((k, v) -> t.put(Integer.toString(k), v));
            ts.add(t);
            Map<String, Long> h = new java.util.TreeMap<>();
            hashes[s].forEach((k, v) -> h.put(Integer.toString(k), v));
            hs.add(h);
            List<int[]> w = new ArrayList<>();
            for (Window x : windows[s]) {
                w.add(new int[] {x.from(), x.to()});
            }
            if (openFrom[s] >= 0) {
                w.add(new int[] {openFrom[s], -1});
            }
            ws.add(w);
        }
        m.put("v", 1);
        m.put("turns", ts);
        m.put("dropped", dropped);
        m.put("left", left);
        m.put("windows", ws);
        m.put("last_turn", lastTurn);
        m.put("hashes", hs);
        m.put("mismatches", hashMismatches);
        m.put("compared", hashesCompared);
        return JSON.writeValueAsString(m);
    }

    /** toJson의 반대. 되살린 기록은 더 넣지 않는다 (판은 끝났다) */
    public static MatchLog fromJson(String json) {
        tools.jackson.databind.JsonNode n = JSON.readTree(json);
        MatchLog l = new MatchLog();
        for (int s = 0; s < SEATS; s++) {
            tools.jackson.databind.JsonNode t = n.path("turns").path(s);
            for (var it = t.properties().iterator(); it.hasNext();) {
                var e = it.next();
                int turn = Integer.parseInt(e.getKey());
                int[] a = new int[e.getValue().size()];
                for (int i = 0; i < a.length; i++) {
                    a[i] = e.getValue().get(i).asInt();
                }
                l.turns[s].put(turn, a);
                l.ints[s] += a.length;
                l.seen[s].set(turn);
            }
            l.dropped[s] = n.path("dropped").path(s).asBoolean(false);
            l.left[s] = n.path("left").path(s).asBoolean(false);
            l.lastTurn[s] = n.path("last_turn").path(s).asInt(-1);
            for (tools.jackson.databind.JsonNode w : n.path("windows").path(s)) {
                int to = w.path(1).asInt(-1);
                if (to < 0) {
                    l.openFrom[s] = w.path(0).asInt(0);
                } else {
                    l.windows[s].add(new Window(w.path(0).asInt(0), to));
                }
            }
            tools.jackson.databind.JsonNode h = n.path("hashes").path(s);
            for (var it = h.properties().iterator(); it.hasNext();) {
                var e = it.next();
                int turn = Integer.parseInt(e.getKey());
                l.hashes[s].put(turn, e.getValue().asLong());
                l.hashSeen[s].set(turn);
            }
        }
        l.hashMismatches = n.path("mismatches").asInt(0);
        l.hashesCompared = n.path("compared").asInt(0);
        return l;
    }

    private static final tools.jackson.databind.ObjectMapper JSON = tools.jackson.databind.json.JsonMapper.builder()
            .build();

    /** 사본: int[]는 나눠 쓴다 (넣은 뒤 바꾸지 않는다) */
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
                List.copyOf(ws));
    }
}
