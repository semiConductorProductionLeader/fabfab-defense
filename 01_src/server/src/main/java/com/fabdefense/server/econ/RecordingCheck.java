package com.fabdefense.server.econ;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import tools.jackson.databind.JsonNode;

/**
 * 올린 녹화의 입력 검사 (37 §4 결과 올리기 4). 설정은 보지 않는다 (서버가 장부의 설정으로 바꿔 넣는다).
 * 통과하면 재생에 넣을 입력 줄 [턴, 플레이어, 명령…]을 돌려준다.
 */
public final class RecordingCheck {
    public static final int MAX_FINAL_TURN = 216_000;
    public static final int MAX_ROW_INTS = 160;
    public static final int CMD_SIZE = 5;
    public static final int SENDER_SYSTEM = -1;
    /** 시스템 명령 (클라이언트 Cmd): 끊김·돌아옴·떠남. 대상 자리는 c[2] */
    public static final Set<Integer> SYSTEM_OPS = Set.of(100, 101, 102);
    /** 녹화 한 턴의 시스템 명령은 자리마다 하나씩, 여유를 두어 3개까지 */
    public static final int MAX_SYSTEM_CMDS = 3;
    /** 턴 한도의 여유 (37 §4) */
    public static final int TURN_SLACK = 100;

    /** error가 null이면 통과 */
    public record Checked(String error, int finalTurn, List<List<Integer>> rows) {
        static Checked fail(String error) {
            return new Checked(error, 0, List.of());
        }
    }

    private RecordingCheck() {
    }

    public static Checked check(JsonNode rec, MatchBook.Entry e, long nowMs, long minTurnMs) {
        if (rec == null || !rec.isObject()) {
            return Checked.fail("recording");
        }
        JsonNode ft = rec.get("final_turn");
        if (ft == null || !ft.isIntegralNumber() || !ft.canConvertToInt() || ft.intValue() < 0
                || ft.intValue() > MAX_FINAL_TURN) {
            return Checked.fail("final_turn");
        }
        int finalTurn = ft.intValue();
        if (minTurnMs > 0 && finalTurn > (nowMs - e.startedMs) / minTurnMs + TURN_SLACK) {
            return Checked.fail("final_turn too fast");
        }
        JsonNode turns = rec.get("turns");
        if (turns == null || !turns.isArray()) {
            return Checked.fail("turns");
        }
        // 317 §4-3: 협동인데 기록이 없으면(판 노드가 사라짐) 기록 비교 없이 모양만 본다 — settle이 보류(no_log) → 재생
        boolean noLog = !e.solo && e.log == null;
        MatchLog.View log = e.solo || noLog ? null : e.log.view();
        List<List<Integer>> rows = new ArrayList<>(turns.size());
        Set<Long> seen = new HashSet<>();
        for (JsonNode row : turns) {
            List<Integer> r = ints(row);
            if (r == null || r.size() <= 2 || (r.size() - 2) % CMD_SIZE != 0 || r.size() - 2 > MAX_ROW_INTS) {
                return Checked.fail("row shape");
            }
            int t = r.get(0);
            int p = r.get(1);
            if (t < 0 || t >= finalTurn) {
                return Checked.fail("row turn");
            }
            if (!seen.add(((long) t << 8) | (p & 0xff))) {
                return Checked.fail("row twice");
            }
            List<Integer> cmds = r.subList(2, r.size());
            String err;
            if (p == SENDER_SYSTEM) {
                err = noLog ? systemShape(cmds) : log == null ? "system row in solo" : system(t, cmds, log);
            } else if (p == 0 || (p == 1 && !e.solo)) {
                err = player(p, t, cmds, log);
            } else {
                err = "row player";
            }
            if (err != null) {
                return Checked.fail(err);
            }
            rows.add(List.copyOf(r));
        }
        if (log != null) {
            String err = missing(rows, finalTurn, log);
            if (err != null) {
                return Checked.fail(err);
            }
        }
        return new Checked(null, finalTurn, rows);
    }

    /** 모든 명령의 보낸 사람 = p, 협동은 서버 기록과 같아야 한다 */
    private static String player(int p, int t, List<Integer> cmds, MatchLog.View log) {
        for (int i = 0; i < cmds.size(); i += CMD_SIZE) {
            if (cmds.get(i + 1) != p) {
                return "sender";
            }
        }
        if (log != null && !same(cmds, log.at(p, t))) {
            return "differs from relay";
        }
        return null;
    }

    /** 기록이 없을 때(317 §4-3) 시스템 줄은 수·모양만 (끊김 구간은 모른다 — 재생이 판가름한다) */
    private static String systemShape(List<Integer> cmds) {
        if (cmds.size() > MAX_SYSTEM_CMDS * CMD_SIZE) {
            return "system count";
        }
        for (int i = 0; i < cmds.size(); i += CMD_SIZE) {
            int target = cmds.get(i + 2);
            if (!SYSTEM_OPS.contains(cmds.get(i)) || cmds.get(i + 1) != SENDER_SYSTEM || target < 0
                    || target >= MatchLog.SEATS || cmds.get(i + 3) != 0 || cmds.get(i + 4) != 0) {
                return "system shape";
            }
        }
        return null;
    }

    /** [100|101|102, −1, 대상, 0, 0], 대상 자리는 그 턴에 끊겼거나 떠났어야 한다 (끊김 구간) */
    private static String system(int t, List<Integer> cmds, MatchLog.View log) {
        if (cmds.size() > MAX_SYSTEM_CMDS * CMD_SIZE) {
            return "system count";
        }
        for (int i = 0; i < cmds.size(); i += CMD_SIZE) {
            int target = cmds.get(i + 2);
            if (!SYSTEM_OPS.contains(cmds.get(i)) || cmds.get(i + 1) != SENDER_SYSTEM || target < 0
                    || target >= MatchLog.SEATS || cmds.get(i + 3) != 0 || cmds.get(i + 4) != 0) {
                return "system shape";
            }
            if (!log.droppedAt(target, t)) {
                return "system target not dropped";
            }
        }
        return null;
    }

    /** 서버 기록에 있는데 녹화에 없는 입력: 그 자리가 그 턴에 끊겨 있었을 때만 (27 §5) */
    private static String missing(List<List<Integer>> rows, int finalTurn, MatchLog.View log) {
        Set<Long> have = new HashSet<>();
        for (List<Integer> r : rows) {
            have.add(((long) r.get(0) << 8) | (r.get(1) & 0xff));
        }
        for (int p = 0; p < MatchLog.SEATS; p++) {
            for (int t : log.turnsOf(p)) {
                if (t < finalTurn && !have.contains(((long) t << 8) | p) && !log.droppedAt(p, t)) {
                    return "missing relayed input";
                }
            }
        }
        return null;
    }

    private static boolean same(List<Integer> cmds, int[] relayed) {
        if (relayed == null || relayed.length != cmds.size()) {
            return false;
        }
        for (int i = 0; i < relayed.length; i++) {
            if (cmds.get(i) != relayed[i]) {
                return false;
            }
        }
        return true;
    }

    private static List<Integer> ints(JsonNode row) {
        if (row == null || !row.isArray()) {
            return null;
        }
        List<Integer> out = new ArrayList<>(row.size());
        for (JsonNode x : row) {
            if (!x.isIntegralNumber() || !x.canConvertToInt()) {
                return null;
            }
            out.add(x.intValue());
        }
        return out;
    }
}
