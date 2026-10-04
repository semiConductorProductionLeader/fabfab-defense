package com.fabdefense.server.game;

import com.fabdefense.server.econ.MatchLog;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.LongSupplier;

/**
 * 한 판의 두 자리. 입력·해시를 두 자리 모두에게 릴레이하고 나가기·끊김·재접속을 처리한다 (구현사항 25 §3, 27 §3).
 * 자기 자신으로 잠근다: 떠난·끊긴 쪽의 마지막 릴레이가 끝난 뒤에 알림이 나간다 (순서 약속, 11 §3).
 * 연결 닫기는 잠금을 푼 뒤에 한다: 닫기가 같은 스레드에서 끊김 콜백(Lobby 잠금)을 부르므로,
 * 잠금 안에서 닫으면 Lobby → Match 순서가 뒤집혀 교착한다 (최종 리뷰 I3).
 */
public class Match {
    public static final int SEATS = 2;
    /** 돌아오는 중인 자리에 모아 둘 릴레이 최대 수 (60초 × 20턴 × 2명 ≈ 2400) */
    public static final int MAX_BUFFERED = 5000;
    /** 시간 상한 여유 턴 (287 §3-1): 입력 지연 최대 10턴 + 늦게 닿는 몫, 10초 */
    public static final int TURN_SLACK = 200;

    public enum SeatState { CONNECTED, DISCONNECTED, REJOINING, GONE }

    private final String id;
    private final String version;
    private final String[] tokens;
    private final int delay;
    private final Timers timers;
    private final long reconnectWaitMs;
    private final Client[] clients;
    /** 자리별 입력 기록 (37 §4, 판 결과 검사용) */
    private final MatchLog log;
    /** 두 자리 닉네임 {a, n, num} 또는 null (272 §3-3). rejoined에 싣는다 (메모리뿐) */
    private volatile List<Map<String, Object>> names = List.of();
    private final SeatState[] state = {SeatState.CONNECTED, SeatState.CONNECTED};
    private final Timers.Handle[] deadline = new Timers.Handle[SEATS];
    /** 자리가 turn을 한 번이라도 보냈나 (이탈 제재, 29 §3) */
    private final boolean[] sentTurn = new boolean[SEATS];
    @SuppressWarnings("unchecked")
    private final List<Map<String, Object>>[] buffer = new List[] {new ArrayList<>(), new ArrayList<>()};
    private boolean over;
    /** 재접속 번호: 돌아오기 시작할 때마다 하나씩. 자리마다 지금 기다리는 번호 (최종 리뷰 I1) */
    private int rejoinCount;
    private final int[] rejoinNo = new int[SEATS];
    /** 잠금을 푼 뒤 닫을 연결 */
    private final List<Client> closing = new ArrayList<>();
    /** 턴 시간 상한 (287 §3-1): 판 시작 ms·턴 최소 ms(0 = 끔)·단조 시계 (Lobby가 같은 시계로 준다) */
    private long startedMs;
    private long minTurnMs;
    private LongSupplier clock = Lobby::monoMs;

    public Match(String id, Client[] seats, String version, String[] tokens, int delay, Timers timers,
            long reconnectWaitMs, MatchLog log) {
        this.log = log;
        this.id = id;
        this.clients = seats.clone();
        this.version = version;
        this.tokens = tokens.clone();
        this.delay = delay;
        this.timers = timers;
        this.reconnectWaitMs = reconnectWaitMs;
    }

    public String id() {
        return id;
    }

    /** 턴 번호 시간 상한을 켠다: n ≤ (지금 − 시작) / minTurnMs + TURN_SLACK. minTurnMs 0이면 끔 */
    public synchronized void boundTurns(long startedMs, long minTurnMs, LongSupplier clock) {
        this.startedMs = startedMs;
        this.minTurnMs = minTurnMs;
        this.clock = clock;
    }

    private boolean tooEarly(int n) {
        return minTurnMs > 0 && n > (clock.getAsLong() - startedMs) / minTurnMs + TURN_SLACK;
    }

    public synchronized SeatState state(int seat) {
        return state[seat];
    }

    /** body = Messages.turn / Messages.hash 결과. p는 자리로 채운다 (클라이언트 값을 믿지 않는다). */
    public void relay(int seat, Client from, Map<String, Object> body) {
        synchronized (this) {
            relayLocked(seat, from, body);
        }
        closePending();
    }

    private void relayLocked(int seat, Client from, Map<String, Object> body) {
        if (clients[seat] != from || state[seat] != SeatState.CONNECTED) {
            return;
        }
        int n = (Integer) body.get("n");
        if (tooEarly(n)) {
            return; // 판 시간보다 앞선 턴: 나르지도 적지도 않는다 (287 §3-1)
        }
        boolean empty = false;
        if ("turn".equals(body.get("t"))) {
            @SuppressWarnings("unchecked")
            List<Integer> cmds = (List<Integer>) body.get("c");
            MatchLog.Add r = log.add(seat, n, cmds);
            if (r == MatchLog.Add.REJECT) {
                return; // 같은 턴 두 번째: 두 기기도 처음 것만 쓴다 (287 §3-2)
            }
            empty = r == MatchLog.Add.TRUNCATED; // 정수 한도를 넘음: 빈 입력으로 (287 §3-3)
            sentTurn[seat] = true;
        } else if ("hash".equals(body.get("t"))) {
            if (!log.hash(seat, n, (Long) body.get("h"))) { // 224 §3-4
                return;
            }
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("t", body.get("t"));
        out.put("p", seat);
        body.forEach((k, v) -> {
            if (!k.equals("t")) {
                out.put(k, v);
            }
        });
        if (empty) {
            out.put("c", List.of());
        }
        for (int s = 0; s < SEATS; s++) {
            if (state[s] == SeatState.CONNECTED) {
                send(s, out);
            } else if (state[s] == SeatState.REJOINING) {
                buffer[s].add(out);
                if (buffer[s].size() > MAX_BUFFERED) {
                    failRejoin(s);
                }
            }
        }
        settle();
    }

    /**
     * 끊긴 자리로 돌아오기 (27 §3). 성공하면 자리 번호, 아니면 −1.
     * 자리가 아직 연결돼 있으면(서버가 옛 연결의 끊김을 모름) 옛 연결을 떼고 닫는다.
     */
    public int rejoin(Client c, String token, String clientVersion) {
        int seat;
        synchronized (this) {
            seat = rejoinLocked(c, token, clientVersion);
        }
        closePending();
        return seat;
    }

    private int rejoinLocked(Client c, String token, String clientVersion) {
        int seat = seatOf(token);
        if (seat < 0 || over || state[seat] == SeatState.GONE || !version.equals(clientVersion)) {
            return -1;
        }
        int other = 1 - seat;
        if (state[other] != SeatState.CONNECTED) {
            return -1;
        }
        Client old = clients[seat];
        clients[seat] = c;
        switch (state[seat]) {
            case CONNECTED -> {
                markDisconnected(seat);
                toRejoining(seat);
            }
            case DISCONNECTED -> toRejoining(seat);
            // 이미 스냅샷을 요청했다: 올 스냅샷과 모아 둔 릴레이가 새 연결에도 그대로 맞다 (최종 리뷰 I2)
            case REJOINING -> { }
            case GONE -> throw new IllegalStateException();
        }
        if (old != c) {
            closing.add(old);
        }
        return seat;
    }

    /** 판을 열 때 Lobby가 넣는다 (272 §3-3) */
    public void setNames(List<Map<String, Object>> names) {
        this.names = names;
    }

    /** 동료가 만든 스냅샷을 돌아오는 쪽에 전달하고 모아 둔 릴레이를 이어 보낸다 (27 §3). */
    public void snapshot(int seat, Client from, int n, Object data) {
        synchronized (this) {
            snapshotLocked(seat, from, n, data);
        }
        closePending();
    }

    private void snapshotLocked(int seat, Client from, int n, Object data) {
        int other = 1 - seat;
        if (clients[seat] != from || state[seat] != SeatState.CONNECTED || state[other] != SeatState.REJOINING
                || n != rejoinNo[other]) {
            return;
        }
        cancelDeadline(other);
        state[other] = SeatState.CONNECTED;
        Map<String, Object> rejoined = Messages.msg("rejoined", "player", other, "delay", delay, "snapshot", data);
        if (!names.isEmpty()) {
            rejoined.put("names", names);
        }
        send(other, rejoined);
        for (Map<String, Object> m : buffer[other]) {
            send(other, m);
        }
        buffer[other].clear();
    }

    /**
     * 판 나가기: 재접속 대기 없이 동료에게 peer_left (19 §4).
     * 이탈 제재에 셀 나가기면 참: 이 자리가 turn을 보냈고 동료가 떠나지 않았다 (29 §3).
     */
    public boolean leave(int seat, Client from) {
        boolean counted = false;
        synchronized (this) {
            if (clients[seat] == from && state[seat] != SeatState.GONE) {
                counted = sentTurn[seat] && state[1 - seat] != SeatState.GONE;
                log.left(seat);
                gone(seat);
                settle();
            }
        }
        closePending();
        return counted;
    }

    /** 연결이 닫힘: 재접속 대기 (27 §3). 자리의 지금 연결이 아니면(재접속으로 바뀐 옛 연결) 무시. */
    public void disconnected(int seat, Client from) {
        synchronized (this) {
            disconnectedLocked(seat, from);
        }
        closePending();
    }

    private void disconnectedLocked(int seat, Client from) {
        if (clients[seat] != from) {
            return;
        }
        if (state[seat] == SeatState.CONNECTED) {
            markDisconnected(seat);
        } else if (state[seat] == SeatState.REJOINING) {
            // 돌아오던 연결이 또 끊김: 마감은 그대로. 동료에게 다시 알려 다시 혼자 진행하게 하고,
            // 다음 재접속에 새 번호로 스냅샷을 다시 받는다 (최종 리뷰 I1)
            state[seat] = SeatState.DISCONNECTED;
            buffer[seat].clear();
            int other = 1 - seat;
            if (state[other] == SeatState.CONNECTED) {
                send(other, Messages.msg("peer_disconnected", "player", seat));
            }
        }
        settle();
    }

    private void markDisconnected(int seat) {
        state[seat] = SeatState.DISCONNECTED;
        log.dropped(seat);
        deadline[seat] = timers.schedule(() -> expire(seat), reconnectWaitMs);
        int other = 1 - seat;
        if (state[other] == SeatState.CONNECTED) {
            send(other, Messages.msg("peer_disconnected", "player", seat));
        }
    }

    private void toRejoining(int seat) {
        state[seat] = SeatState.REJOINING;
        buffer[seat].clear();
        rejoinNo[seat] = ++rejoinCount;
        send(1 - seat, Messages.msg("peer_reconnected", "player", seat, "n", rejoinNo[seat]));
    }

    private void failRejoin(int seat) {
        send(seat, Messages.error("REJOIN_FAILED"));
        gone(seat);
    }

    private int seatOf(String token) {
        byte[] t = token.getBytes(StandardCharsets.UTF_8);
        int found = -1;
        for (int s = 0; s < SEATS; s++) {
            if (MessageDigest.isEqual(tokens[s].getBytes(StandardCharsets.UTF_8), t)) {
                found = s;
            }
        }
        return found;
    }

    public synchronized boolean over() {
        return over;
    }

    private void expire(int seat) {
        synchronized (this) {
            if (state[seat] == SeatState.REJOINING) {
                failRejoin(seat);
            } else if (state[seat] == SeatState.DISCONNECTED) {
                gone(seat);
            }
            settle();
        }
        closePending();
    }

    /** 자리를 떠남으로. 동료가 연결돼 있으면 peer_left. */
    private void gone(int seat) {
        cancelDeadline(seat);
        state[seat] = SeatState.GONE;
        log.dropped(seat);
        buffer[seat].clear();
        int other = 1 - seat;
        if (state[other] == SeatState.CONNECTED) {
            send(other, Messages.msg("peer_left", "player", seat));
        }
    }

    /** 연결된 자리가 하나도 없으면 판 끝: 스냅샷을 만들 쪽이 없다 (27 §3). */
    private void settle() {
        if (over) {
            return;
        }
        for (SeatState s : state) {
            if (s == SeatState.CONNECTED) {
                return;
            }
        }
        over = true;
        for (int s = 0; s < SEATS; s++) {
            if (state[s] == SeatState.REJOINING) {
                send(s, Messages.error("REJOIN_FAILED"));
            }
            cancelDeadline(s);
            state[s] = SeatState.GONE;
            buffer[s].clear();
        }
    }

    private void cancelDeadline(int seat) {
        if (deadline[seat] != null) {
            deadline[seat].cancel();
            deadline[seat] = null;
        }
    }

    /** 한 자리 실패가 다른 자리 보내기를 막지 않게. 실패한 자리는 (잠금을 푼 뒤) 닫는다 → 끊김 처리 (25 §2). */
    private void send(int seat, Map<String, Object> msg) {
        try {
            clients[seat].send(msg);
        } catch (RuntimeException e) {
            closing.add(clients[seat]);
        }
    }

    /** 잠금 밖에서 부른다 */
    private void closePending() {
        List<Client> cs;
        synchronized (this) {
            if (closing.isEmpty()) {
                return;
            }
            cs = List.copyOf(closing);
            closing.clear();
        }
        for (Client c : cs) {
            c.close();
        }
    }
}
