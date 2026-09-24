package com.fabdefense.server.game;

import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 한 판의 두 자리. 입력·해시를 두 자리 모두에게 릴레이하고 나가기·끊김·재접속을 처리한다 (구현사항 25 §3, 27 §3).
 * 자기 자신으로 잠근다: 떠난·끊긴 쪽의 마지막 릴레이가 끝난 뒤에 알림이 나간다 (순서 약속, 11 §3).
 */
public class Match {
    public static final int SEATS = 2;

    public enum SeatState { CONNECTED, DISCONNECTED, REJOINING, GONE }

    private final String id;
    private final String version;
    private final String[] tokens;
    private final int delay;
    private final Timers timers;
    private final long reconnectWaitMs;
    private final Client[] clients;
    private final SeatState[] state = {SeatState.CONNECTED, SeatState.CONNECTED};
    private final Timers.Handle[] deadline = new Timers.Handle[SEATS];
    private boolean over;

    public Match(String id, Client[] seats, String version, String[] tokens, int delay, Timers timers,
            long reconnectWaitMs) {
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

    public synchronized SeatState state(int seat) {
        return state[seat];
    }

    /** body = Messages.turn / Messages.hash 결과. p는 자리로 채운다 (클라이언트 값을 믿지 않는다). */
    public synchronized void relay(int seat, Client from, Map<String, Object> body) {
        if (clients[seat] != from || state[seat] != SeatState.CONNECTED) {
            return;
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("t", body.get("t"));
        out.put("p", seat);
        body.forEach((k, v) -> {
            if (!k.equals("t")) {
                out.put(k, v);
            }
        });
        for (int s = 0; s < SEATS; s++) {
            if (state[s] == SeatState.CONNECTED) {
                send(s, out);
            }
        }
    }

    /** 판 나가기: 재접속 대기 없이 동료에게 peer_left (19 §4). */
    public synchronized void leave(int seat, Client from) {
        if (clients[seat] != from || state[seat] == SeatState.GONE) {
            return;
        }
        gone(seat);
        settle();
    }

    /** 연결이 닫힘: 재접속 대기 (27 §3). 자리의 지금 연결이 아니면(재접속으로 바뀐 옛 연결) 무시. */
    public synchronized void disconnected(int seat, Client from) {
        if (clients[seat] != from) {
            return;
        }
        if (state[seat] == SeatState.CONNECTED) {
            state[seat] = SeatState.DISCONNECTED;
            deadline[seat] = timers.schedule(() -> expire(seat), reconnectWaitMs);
            int other = 1 - seat;
            if (state[other] == SeatState.CONNECTED) {
                send(other, Messages.msg("peer_disconnected", "player", seat));
            }
        }
        settle();
    }

    public synchronized boolean over() {
        return over;
    }

    private synchronized void expire(int seat) {
        if (state[seat] != SeatState.DISCONNECTED && state[seat] != SeatState.REJOINING) {
            return;
        }
        gone(seat);
        settle();
    }

    /** 자리를 떠남으로. 동료가 연결돼 있으면 peer_left. */
    private void gone(int seat) {
        cancelDeadline(seat);
        state[seat] = SeatState.GONE;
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
            cancelDeadline(s);
            state[s] = SeatState.GONE;
        }
    }

    private void cancelDeadline(int seat) {
        if (deadline[seat] != null) {
            deadline[seat].cancel();
            deadline[seat] = null;
        }
    }

    /** 한 자리 실패가 다른 자리 보내기를 막지 않게. 실패한 자리는 닫는다 → 끊김 처리 (25 §2). */
    private void send(int seat, Map<String, Object> msg) {
        try {
            clients[seat].send(msg);
        } catch (RuntimeException e) {
            clients[seat].close();
        }
    }
}
